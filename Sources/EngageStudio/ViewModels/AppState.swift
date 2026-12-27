import AppKit
import Foundation
import Observation

public enum StudioTab: String, CaseIterable, Identifiable {
    case compose
    case drafts

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .compose: return "Compose"
        case .drafts: return "Drafts"
        }
    }
}

public struct ToastMessage: Equatable, Identifiable {
    public let id = UUID()
    public let text: String
    public let isError: Bool
}

@MainActor
@Observable
public final class AppState {
    public let dataStore: DataStore
    public let browser: BrowserController
    public let notifications: NotificationService

    // Persisted state
    public var settings: AppSettings
    public var platforms: [Platform]
    public var drafts: [Draft]
    public var seenNotifications: [String]

    // Navigation & UI state
    public var selectedPlatformId: String
    public var studioTab: StudioTab = .compose
    public var isSidebarVisible: Bool = false
    public var showSettingsSheet: Bool = false
    public var showPlatformManagerSheet: Bool = false
    public var dataWarnings: [String] = []
    public var toast: ToastMessage?

    // Composer state
    public var draftKind: DraftKind = .reply
    public var extractedContext: PageContext = .empty
    public var isExtractingContext: Bool = false
    public var useManualContext: Bool = false
    public var manualContext: String = ""
    public var communityOverride: String = ""
    public var selectedCommentId: String? = nil
    public var isPagePickerActive: Bool = false
    public var newPostBasis: NewPostBasis = .channel
    public var selectedFeedPostId: String? = nil
    public var postTopic: String = ""
    public var selectedPostFormat: PostFormat? = .discussion
    public var suggestedTopics: [TopicSuggestion] = []
    public var isSuggestingTopics: Bool = false
    public var selectedPersonaId: String = "everyday-redditor"
    public var selectedTones: Set<String> = ["Casual", "Direct"]
    public var steeringPrompt: String = ""
    public var twoPassHumanize: Bool
    public var scrubArtifacts: Bool

    // Generation state
    public var generationPhase: GenerationPhase = .idle
    public var generationError: String?
    public var generatedAlternates: [DraftAlternate] = []
    public var selectedAlternateIndex: Int = 0
    public var editableTitle: String = ""
    public var editableBody: String = ""
    public var currentHumanityReport: HumanityReport?
    public var lastGenerationMeta: String?
    public var activeEditingDraftId: UUID?

    // CLI model discovery
    public var availableModels: [AgyModelOption] = []
    public var detectedAgyPath: String?
    public var isRefreshingModels: Bool = false
    public var cliStatusMessage: String?

    @ObservationIgnored
    private let generator = DraftGenerator()
    @ObservationIgnored
    private let agyClient = AgyClient()
    @ObservationIgnored
    private var generationTask: Task<Void, Never>?
    @ObservationIgnored
    private var topicTask: Task<Void, Never>?
    @ObservationIgnored
    private var toastDismissTask: Task<Void, Never>?

    public init(dataStore: DataStore = DataStore()) {
        self.dataStore = dataStore
        self.browser = BrowserController()
        self.notifications = NotificationService()

        let snapshot = dataStore.loadAll()
        self.settings = snapshot.settings
        self.platforms = snapshot.platforms
        self.drafts = snapshot.drafts.sorted(by: { $0.updatedAt > $1.updatedAt })
        self.seenNotifications = snapshot.seenNotifications
        self.dataWarnings = snapshot.warnings
        self.twoPassHumanize = snapshot.settings.defaultTwoPassHumanize
        self.scrubArtifacts = snapshot.settings.autoScrubArtifacts

        let initialPlatform = snapshot.platforms.first(where: { $0.id == snapshot.settings.defaultPlatformId && $0.isEnabled })
            ?? snapshot.platforms.first(where: { $0.isEnabled })
            ?? Platform.builtInPlatforms[0]
        self.selectedPlatformId = initialPlatform.id
        self.detectedAgyPath = AgyClient.resolveBinaryPath(pathOverride: snapshot.settings.agyPathOverride)

        browser.onURLChanged = { [weak self] url in
            self?.syncPlatformForURL(url)
        }
        browser.onPageFinished = { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.extractActivePageContext(silent: true)
            }
        }
        browser.onStatusToast = { [weak self] message, isError in
            self?.showToast(message, isError: isError)
        }
        browser.onElementPicked = { [weak self] picked in
            Task { @MainActor [weak self] in
                await self?.handlePickedElement(picked)
            }
        }
        browser.onPickerCancelled = { [weak self] in
            self?.isPagePickerActive = false
        }

        // Restore previous session tabs if any; otherwise start on a clean New Tab.
        browser.restoreSessionIfAvailable()
        notifications.requestAuthorizationIfNeeded()
    }

    public var enabledPlatforms: [Platform] {
        let enabled = platforms.filter(\.isEnabled)
        return enabled.isEmpty ? platforms : enabled
    }

    public var activePlatform: Platform {
        platforms.first(where: { $0.id == selectedPlatformId })
            ?? enabledPlatforms.first
            ?? Platform.builtInPlatforms[0]
    }

    public var isGenerating: Bool {
        generationPhase != .idle
    }

    public var activePersona: Persona {
        Persona.find(id: selectedPersonaId)
    }

    public var selectedComment: CommentNode? {
        guard let id = selectedCommentId else { return nil }
        return extractedContext.comment(id: id)
    }

    public var selectedCommentThread: [CommentNode] {
        guard let id = selectedCommentId else { return [] }
        return extractedContext.ancestorChain(for: id)
    }

    public var selectedFeedPost: FeedPostPreview? {
        guard let id = selectedFeedPostId else { return nil }
        return extractedContext.feedPosts.first(where: { $0.id == id })
    }

    public func selectPlatform(_ platform: Platform) {
        selectedPlatformId = platform.id
        browser.load(urlString: platform.homeURL)
    }

    public func openPlatformInNewTab(_ platform: Platform) {
        selectedPlatformId = platform.id
        browser.createNewTab(urlString: platform.homeURL, switchToTab: true)
    }

    private func syncPlatformForURL(_ url: URL) {
        if let matched = platforms.first(where: { $0.isEnabled && $0.matches(url: url) }) {
            selectedPlatformId = matched.id
        } else if let generic = platforms.first(where: { $0.extractorKind == .genericWeb }) {
            selectedPlatformId = generic.id
        }
    }

    public func extractActivePageContext(silent: Bool = false) async {
        isExtractingContext = true
        defer { isExtractingContext = false }
        let previousURL = extractedContext.url
        let context = await browser.extractContext(for: activePlatform)
        extractedContext = context

        let navigatedToNewPage = previousURL != context.url
        if navigatedToNewPage || communityOverride.isEmpty {
            if !context.community.isEmpty {
                communityOverride = context.community
            }
        }
        if navigatedToNewPage {
            selectedFeedPostId = nil
            suggestedTopics = []
            selectedCommentId = context.focusedCommentId
            // Adapt New Post basis cleanly to whether user is viewing a channel feed or a post thread.
            if context.pageKind == .channelFeed {
                newPostBasis = .channel
            } else if context.pageKind == .postDetail || context.pageKind == .commentPermalink {
                newPostBasis = .post
            }
        } else if let focused = context.focusedCommentId, selectedCommentId == nil {
            selectedCommentId = focused
        } else if let currentSelected = selectedCommentId, context.comment(id: currentSelected) == nil {
            selectedCommentId = context.focusedCommentId
        }

        if !silent {
            if context.hasContent {
                let countNote: String
                if context.pageKind == .channelFeed && !context.feedPosts.isEmpty {
                    countNote = " (\(context.feedPosts.count) channel posts)"
                } else if !context.commentNodes.isEmpty {
                    countNote = " (\(context.commentNodes.count) comments)"
                } else {
                    countNote = ""
                }
                showToast("Extracted \(context.pageKind.displayLabel.lowercased()) from \(activePlatform.name)\(countNote)")
            } else {
                showToast("Little text found on this page — use Manual Context if needed.", isError: false)
            }
        }
    }

    public func selectCommentForReply(_ comment: CommentNode?, highlightOnPage: Bool = true) {
        selectedCommentId = comment?.id
        useManualContext = false
        if let comment, highlightOnPage {
            Task {
                await browser.highlightComment(id: comment.id, platform: activePlatform)
            }
        }
    }

    public func togglePagePicker(mode: String) async {
        if isPagePickerActive {
            isPagePickerActive = false
            await browser.stopPagePicker()
        } else {
            isPagePickerActive = true
            await browser.startPagePicker(platform: activePlatform, mode: mode)
            showToast(mode == "post" ? "Click any post on the page (Esc to cancel)" : "Click any comment on the page (Esc to cancel)")
        }
    }

    private func handlePickedElement(_ picked: PickedPageElement) async {
        isPagePickerActive = false
        isSidebarVisible = true
        studioTab = .compose
        useManualContext = false

        // Refresh full page context first so ancestor chain / feed posts are up to date.
        await extractActivePageContext(silent: true)

        if picked.kind == "post" {
            draftKind = .newPost
            newPostBasis = .post
            if let existing = extractedContext.feedPosts.first(where: {
                (!picked.id.isEmpty && $0.id == picked.id) ||
                (!picked.url.isEmpty && $0.url == picked.url) ||
                (!picked.title.isEmpty && $0.title == picked.title)
            }) {
                selectedFeedPostId = existing.id
            } else if !picked.title.isEmpty {
                let synthetic = FeedPostPreview(
                    id: picked.id.isEmpty ? UUID().uuidString : picked.id,
                    title: picked.title,
                    author: picked.author,
                    url: picked.url
                )
                extractedContext.feedPosts.insert(synthetic, at: 0)
                selectedFeedPostId = synthetic.id
            }
            showToast("Selected post for New Post inspiration")
            return
        }

        draftKind = .reply
        if !picked.id.isEmpty, let match = extractedContext.comment(id: picked.id) {
            selectedCommentId = match.id
            let chainLen = extractedContext.ancestorChain(for: match.id).count
            showToast("Replying to \(match.displayAuthor) (thread depth \(chainLen))")
            await browser.highlightComment(id: match.id, platform: activePlatform)
        } else if !picked.body.isEmpty {
            let fallbackId = picked.id.isEmpty ? "picked-\(UUID().uuidString.prefix(6))" : picked.id
            let node = CommentNode(
                id: fallbackId,
                parentId: nil,
                author: picked.author,
                body: picked.body,
                depth: 0,
                isFocused: true
            )
            extractedContext.commentNodes.insert(node, at: 0)
            selectedCommentId = node.id
            showToast("Captured comment by \(node.displayAuthor)")
        }
    }

    public func suggestPostTopics() {
        guard !isSuggestingTopics else { return }
        isSuggestingTopics = true
        generationError = nil

        let platform = activePlatform
        let context = extractedContext
        let basis = newPostBasis
        let comm = communityOverride
        let feedPost = selectedFeedPost
        let hint = postTopic.isEmpty ? steeringPrompt : postTopic
        let model = settings.selectedModel
        let effort = settings.effortLevel
        let agyOverride = settings.agyPathOverride

        topicTask?.cancel()
        topicTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.isSuggestingTopics = false }
            do {
                let topics = try await self.generator.suggestTopics(
                    platform: platform,
                    context: context,
                    basis: basis,
                    communityOverride: comm,
                    selectedFeedPost: feedPost,
                    steeringHint: hint,
                    model: model,
                    effortLevel: effort,
                    agyPathOverride: agyOverride
                )
                self.suggestedTopics = topics
                self.showToast("Suggested \(topics.count) topics for \(comm.isEmpty ? platform.name : comm)")
            } catch is CancellationError {
                // Ignore
            } catch {
                self.generationError = error.localizedDescription
            }
        }
    }

    public func applyTopicSuggestion(_ suggestion: TopicSuggestion) {
        postTopic = suggestion.title
        if !suggestion.angle.isEmpty {
            steeringPrompt = suggestion.angle
        }
        if let matchedFormat = PostFormat.allCases.first(where: {
            $0.displayName.caseInsensitiveCompare(suggestion.format) == .orderedSame
        }) {
            selectedPostFormat = matchedFormat
        }
        showToast("Applied topic: \(suggestion.title.prefix(40))")
    }

    public func pullSelectedTextAsContext() async {
        let selected = await browser.captureSelectedText()
        guard !selected.isEmpty else {
            showToast("Highlight text on the page first.", isError: true)
            return
        }
        extractedContext.selectedText = selected
        useManualContext = false
        showToast("Captured highlighted text (\(selected.count) chars)")
    }

    public func toggleTone(_ tone: String) {
        if selectedTones.contains(tone) {
            selectedTones.remove(tone)
        } else {
            selectedTones.insert(tone)
        }
    }

    public func startGeneration() {
        guard !isGenerating else { return }
        generationError = nil
        activeEditingDraftId = nil

        let request = GenerationRequest(
            kind: draftKind,
            platform: activePlatform,
            context: extractedContext,
            manualContext: useManualContext ? manualContext : "",
            communityOverride: communityOverride,
            targetCommentId: draftKind == .reply ? selectedCommentId : nil,
            newPostBasis: newPostBasis,
            selectedFeedPost: selectedFeedPost,
            postTopic: postTopic,
            postFormat: selectedPostFormat,
            persona: activePersona,
            tones: Persona.availableTones.filter { selectedTones.contains($0) },
            steeringPrompt: steeringPrompt,
            twoPassHumanize: twoPassHumanize,
            scrubArtifacts: scrubArtifacts,
            model: settings.selectedModel,
            effortLevel: settings.effortLevel,
            agyPathOverride: settings.agyPathOverride
        )

        generationTask = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let result = try await self.generator.generate(request: request) { [weak self] phase in
                    Task { @MainActor [weak self] in
                        self?.generationPhase = phase
                    }
                }
                self.generationPhase = .idle
                self.detectedAgyPath = result.rawBinaryPath
                self.generatedAlternates = result.alternates
                self.selectedAlternateIndex = 0
                if let first = result.alternates.first {
                    self.editableTitle = first.title ?? ""
                    self.editableBody = first.body
                    self.currentHumanityReport = result.humanityScores[first.id] ?? HumanityScorer.analyze(first.body)
                }
                let passLabel = result.usedTwoPass ? "2-pass" : "1-pass"
                self.lastGenerationMeta = "\(result.usedModel) · \(passLabel) · \(String(format: "%.1fs", result.durationSeconds))"
                self.notifications.notifyDraftReady(
                    platformName: request.platform.name,
                    count: result.alternates.count,
                    duration: result.durationSeconds
                )
                self.showToast("Generated \(result.alternates.count) drafts")
            } catch is CancellationError {
                self.generationPhase = .idle
            } catch AgyClientError.cancelled {
                self.generationPhase = .idle
            } catch {
                self.generationPhase = .idle
                self.generationError = error.localizedDescription
            }
        }
    }

    public func cancelGeneration() {
        generationTask?.cancel()
        generationTask = nil
        generationPhase = .idle
    }

    public func selectAlternate(index: Int) {
        guard generatedAlternates.indices.contains(index) else { return }
        commitCurrentEditsToSelectedAlternate()
        selectedAlternateIndex = index
        let alt = generatedAlternates[index]
        editableTitle = alt.title ?? ""
        editableBody = alt.body
        currentHumanityReport = HumanityScorer.analyze(alt.body)
    }

    public func updateEditableBody(_ newBody: String) {
        editableBody = newBody
        currentHumanityReport = HumanityScorer.analyze(newBody)
        if generatedAlternates.indices.contains(selectedAlternateIndex) {
            generatedAlternates[selectedAlternateIndex].body = newBody
        }
    }

    public func updateEditableTitle(_ newTitle: String) {
        editableTitle = newTitle
        if generatedAlternates.indices.contains(selectedAlternateIndex) {
            generatedAlternates[selectedAlternateIndex].title = draftKind == .newPost ? newTitle : nil
        }
    }

    public func scrubCurrentDraft() {
        let scrubbedBody = HumanityScorer.scrub(editableBody)
        updateEditableBody(scrubbedBody)
        if draftKind == .newPost {
            updateEditableTitle(HumanityScorer.scrub(editableTitle))
        }
        showToast("Scrubbed AI artifacts (Score: \(currentHumanityReport?.score ?? 0))")
    }

    private func commitCurrentEditsToSelectedAlternate() {
        guard generatedAlternates.indices.contains(selectedAlternateIndex) else { return }
        generatedAlternates[selectedAlternateIndex].body = editableBody
        if draftKind == .newPost {
            generatedAlternates[selectedAlternateIndex].title = editableTitle
        }
    }

    public func saveCurrentDraft() {
        let trimmedBody = editableBody.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedBody.isEmpty else {
            showToast("Nothing to save yet.", isError: true)
            return
        }
        commitCurrentEditsToSelectedAlternate()
        let report = HumanityScorer.analyze(trimmedBody)
        let now = Date()
        let alts = generatedAlternates.isEmpty
            ? [DraftAlternate(label: "Main Draft", body: trimmedBody, title: draftKind == .newPost ? editableTitle : nil)]
            : generatedAlternates
        let community = communityOverride.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? extractedContext.community
            : communityOverride.trimmingCharacters(in: .whitespacesAndNewlines)
        let toneList = Persona.availableTones.filter { selectedTones.contains($0) }

        if let existingId = activeEditingDraftId,
           let idx = drafts.firstIndex(where: { $0.id == existingId }) {
            drafts[idx].title = draftKind == .newPost ? editableTitle : ""
            drafts[idx].body = trimmedBody
            drafts[idx].alternates = alts
            drafts[idx].tones = toneList
            drafts[idx].personaId = activePersona.id
            drafts[idx].personaName = activePersona.name
            drafts[idx].community = community
            drafts[idx].humanityScore = report.score
            drafts[idx].updatedAt = now
            let updated = drafts.remove(at: idx)
            drafts.insert(updated, at: 0)
        } else {
            let newDraft = Draft(
                id: UUID(),
                kind: draftKind,
                platformId: activePlatform.id,
                platformName: activePlatform.name,
                community: community,
                sourceURL: browser.currentURLString,
                title: draftKind == .newPost ? editableTitle : "",
                body: trimmedBody,
                alternates: alts,
                tones: toneList,
                personaId: activePersona.id,
                personaName: activePersona.name,
                humanityScore: report.score,
                createdAt: now,
                updatedAt: now
            )
            drafts.insert(newDraft, at: 0)
            activeEditingDraftId = newDraft.id
        }

        persistDrafts()
        showToast("Saved draft to library")
    }

    public func loadDraftIntoComposer(_ draft: Draft) {
        activeEditingDraftId = draft.id
        draftKind = draft.kind
        if platforms.contains(where: { $0.id == draft.platformId }) {
            selectedPlatformId = draft.platformId
        }
        communityOverride = draft.community
        selectedPersonaId = draft.personaId
        selectedTones = Set(draft.tones)
        generatedAlternates = draft.alternates
        selectedAlternateIndex = draft.alternates.firstIndex(where: { $0.body == draft.body }) ?? 0
        editableTitle = draft.title
        editableBody = draft.body
        currentHumanityReport = HumanityScorer.analyze(draft.body)
        studioTab = .compose
        showToast("Loaded draft into composer")
    }

    public func swapDraftAlternate(draftId: UUID, alternate: DraftAlternate) {
        guard let idx = drafts.firstIndex(where: { $0.id == draftId }) else { return }
        drafts[idx].body = alternate.body
        if drafts[idx].kind == .newPost, let title = alternate.title {
            drafts[idx].title = title
        }
        drafts[idx].humanityScore = HumanityScorer.analyze(alternate.body).score
        drafts[idx].updatedAt = Date()
        persistDrafts()
        showToast("Swapped active draft to \"\(alternate.label)\"")
    }

    public func deleteDraft(_ draft: Draft) {
        drafts.removeAll(where: { $0.id == draft.id })
        if activeEditingDraftId == draft.id {
            activeEditingDraftId = nil
        }
        persistDrafts()
        showToast("Deleted draft")
    }

    public func insertIntoActivePage(_ text: String) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            showToast("Draft is empty.", isError: true)
            return
        }
        let outcome = await browser.insertReply(
            trimmed,
            platform: activePlatform,
            targetCommentId: draftKind == .reply ? selectedCommentId : nil,
            postTitle: draftKind == .newPost ? editableTitle : nil
        )
        switch outcome {
        case .inserted(let selector):
            showToast("Inserted into \(selector)")
        case .copiedFallback(let reason):
            showToast(reason)
        case .failed(let msg):
            showToast(msg, isError: true)
        }
    }

    public func copyText(_ text: String, label: String = "Copied to clipboard") {
        BrowserController.copyToClipboard(text)
        showToast(label)
    }

    public func openDraftSourceURL(_ urlString: String) {
        guard !urlString.isEmpty else { return }
        browser.load(urlString: urlString)
    }

    // MARK: - Settings & Platform Persistence

    public func updateSettings(_ newSettings: AppSettings) {
        settings = newSettings
        twoPassHumanize = newSettings.defaultTwoPassHumanize
        scrubArtifacts = newSettings.autoScrubArtifacts
        detectedAgyPath = AgyClient.resolveBinaryPath(pathOverride: newSettings.agyPathOverride)
        do {
            try dataStore.saveSettings(newSettings)
            showToast("Saved settings")
        } catch {
            showToast("Failed to save settings: \(error.localizedDescription)", isError: true)
        }
    }

    public func savePlatforms(_ newPlatforms: [Platform]) {
        platforms = newPlatforms
        if !platforms.contains(where: { $0.id == selectedPlatformId }), let first = platforms.first {
            selectedPlatformId = first.id
        }
        do {
            try dataStore.savePlatforms(newPlatforms)
            showToast("Saved platforms")
        } catch {
            showToast("Failed to save platforms: \(error.localizedDescription)", isError: true)
        }
    }

    private func persistDrafts() {
        do {
            try dataStore.saveDrafts(drafts)
        } catch {
            showToast("Failed to save drafts: \(error.localizedDescription)", isError: true)
        }
    }

    public func refreshAvailableModels(pathOverride: String? = nil) async {
        isRefreshingModels = true
        cliStatusMessage = "Checking agy CLI and fetching models..."
        defer { isRefreshingModels = false }
        let override = pathOverride ?? settings.agyPathOverride
        do {
            let result = try await agyClient.listModels(pathOverride: override)
            availableModels = result.models
            detectedAgyPath = result.binaryPath
            cliStatusMessage = "Connected (\(result.models.count) models) at \(result.binaryPath)"
        } catch {
            detectedAgyPath = AgyClient.resolveBinaryPath(pathOverride: override)
            cliStatusMessage = error.localizedDescription
        }
    }

    public func revealDataFolder() {
        NSWorkspace.shared.open(dataStore.baseDirectory)
    }

    public func backupDataNow() {
        do {
            let destination = try dataStore.backupAll()
            showToast("Backup saved to \(destination.lastPathComponent)")
        } catch {
            showToast("Backup failed: \(error.localizedDescription)", isError: true)
        }
    }

    public func showToast(_ text: String, isError: Bool = false) {
        toastDismissTask?.cancel()
        toast = ToastMessage(text: text, isError: isError)
        toastDismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 3_200_000_000)
            guard !Task.isCancelled else { return }
            self?.toast = nil
        }
    }
}
