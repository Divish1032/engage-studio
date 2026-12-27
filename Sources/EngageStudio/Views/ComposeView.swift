import SwiftUI

struct ComposeView: View {
    @Bindable var state: AppState
    @State private var commentSearchText = ""
    @State private var showThreadTree = true
    @State private var showFullPostBody = false
    @State private var showChannelFeedPicker = false

    private var filteredComments: [CommentNode] {
        let q = commentSearchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return state.extractedContext.commentNodes }
        return state.extractedContext.commentNodes.filter { node in
            node.author.lowercased().contains(q) || node.body.lowercased().contains(q)
        }
    }

    private var selectedAncestorIds: Set<String> {
        guard let selectedId = state.selectedCommentId else { return [] }
        let chain = state.extractedContext.ancestorChain(for: selectedId)
        return Set(chain.dropLast().map(\.id))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                modeAndPlatformHeader

                if state.draftKind == .reply {
                    replyContextCard
                } else {
                    newPostContextCard
                    newPostTopicCard
                }

                voiceCard
                steeringCard
                generateButtonRow

                if let error = state.generationError {
                    SectionCard {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.octagon.fill")
                                .foregroundStyle(.red)
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Generation Error")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.red)
                                Text(error)
                                    .font(.caption)
                                    .textSelection(.enabled)
                                    .foregroundStyle(.primary)
                            }
                            Spacer()
                            Button {
                                state.generationError = nil
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.caption2)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                if !state.generatedAlternates.isEmpty || !state.editableBody.isEmpty {
                    outputCard
                }
            }
            .padding(12)
        }
    }

    // MARK: - Mode & Platform Header

    private var modeAndPlatformHeader: some View {
        HStack(spacing: 8) {
            Picker("Mode", selection: $state.draftKind) {
                ForEach(DraftKind.allCases) { kind in
                    Label(kind.displayName, systemImage: kind.symbolName)
                        .tag(kind)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            Spacer(minLength: 4)

            HStack(spacing: 4) {
                Image(systemName: state.activePlatform.symbolName)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Color(hex: state.activePlatform.accentHex))
                Text(state.activePlatform.name)
                    .font(.caption.weight(.medium))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color(hex: state.activePlatform.accentHex).opacity(0.12), in: Capsule())
        }
    }

    // MARK: - Reply Context & Nested Comment Thread Card

    private var replyContextCard: some View {
        let accent = Color(hex: state.activePlatform.accentHex)

        return SectionCard {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 6) {
                    Label("Reply Context", systemImage: "bubble.left.and.text.bubble.right")
                        .font(.caption.weight(.semibold))
                    if state.extractedContext.hasContent {
                        Text(state.extractedContext.pageKind.displayLabel)
                            .font(.system(size: 10, weight: .medium))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.primary.opacity(0.06), in: Capsule())
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Toggle("Manual", isOn: $state.useManualContext)
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                        .font(.caption2)
                }

                TextField("Community (e.g. r/OpenAI, owner/repo)", text: $state.communityOverride)
                    .textFieldStyle(.roundedBorder)
                    .font(.caption)

                if state.useManualContext {
                    TextEditor(text: $state.manualContext)
                        .font(.system(size: 12))
                        .frame(minHeight: 84, maxHeight: 150)
                        .scrollContentBackground(.hidden)
                        .padding(6)
                        .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.primary.opacity(0.10)))
                } else {
                    // Action bar for extracting / picking a comment directly on the page
                    HStack(spacing: 6) {
                        Button {
                            Task { await state.togglePagePicker(mode: "comment") }
                        } label: {
                            Label(
                                state.isPagePickerActive ? "Cancel Pick" : "Pick Comment",
                                systemImage: state.isPagePickerActive ? "xmark.circle.fill" : "cursorarrow.click.2"
                            )
                            .font(.caption2.weight(.semibold))
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(state.isPagePickerActive ? .orange : accent)
                        .controlSize(.small)
                        .disabled(state.browser.activeTab.isNewTabPage)
                        .help("Click any nested comment directly on the webpage to target its full thread")

                        Button {
                            Task { await state.extractActivePageContext() }
                        } label: {
                            Label("Refresh", systemImage: "arrow.triangle.2.circlepath")
                                .font(.caption2)
                        }
                        .controlSize(.small)
                        .disabled(state.browser.activeTab.isNewTabPage)

                        Button {
                            Task { await state.pullSelectedTextAsContext() }
                        } label: {
                            Label("Selection", systemImage: "selection.pin.in.out")
                                .font(.caption2)
                        }
                        .controlSize(.small)
                        .disabled(state.browser.activeTab.isNewTabPage)

                        Spacer()
                    }

                    if state.extractedContext.hasContent {
                        // Original post summary
                        VStack(alignment: .leading, spacing: 4) {
                            if !state.extractedContext.title.isEmpty {
                                Text(state.extractedContext.title)
                                    .font(.caption.weight(.semibold))
                                    .lineLimit(2)
                            }
                            HStack(spacing: 6) {
                                if !state.extractedContext.community.isEmpty {
                                    Text(state.extractedContext.community)
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(accent)
                                }
                                if !state.extractedContext.author.isEmpty {
                                    Text("OP: \(state.extractedContext.author)")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                if !state.extractedContext.flair.isEmpty {
                                    Text(state.extractedContext.flair)
                                        .font(.system(size: 9.5, weight: .medium))
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(Color.primary.opacity(0.06), in: Capsule())
                                        .foregroundStyle(.secondary)
                                }
                            }
                            if !state.extractedContext.body.isEmpty {
                                Text(state.extractedContext.body)
                                    .font(.caption2)
                                    .lineLimit(showFullPostBody ? 12 : 2)
                                    .foregroundStyle(.secondary)
                                if state.extractedContext.body.count > 160 {
                                    Button(showFullPostBody ? "Show less" : "Show post body") {
                                        showFullPostBody.toggle()
                                    }
                                    .buttonStyle(.link)
                                    .font(.caption2)
                                }
                            }
                        }

                        // Highlighted phrase if user used Selection
                        if !state.extractedContext.selectedText.isEmpty {
                            HStack(alignment: .top, spacing: 6) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Highlighted Quote")
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(.blue)
                                    Text(state.extractedContext.selectedText)
                                        .font(.caption2)
                                        .lineLimit(3)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button {
                                    state.extractedContext.selectedText = ""
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 9))
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(6)
                            .background(Color.blue.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
                        }

                        // Active selected thread breadcrumb (Root -> ... -> Target Comment)
                        if !state.selectedCommentThread.isEmpty {
                            selectedThreadChainBox(accent: accent)
                        }

                        // Interactive nested comment thread tree
                        if !state.extractedContext.commentNodes.isEmpty {
                            commentThreadBrowser(accent: accent)
                        }
                    } else {
                        Text("Open a post or thread, then click Refresh or Pick Comment directly on the page.")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private func selectedThreadChainBox(accent: Color) -> some View {
        let chain = state.selectedCommentThread
        return VStack(alignment: .leading, spacing: 5) {
            HStack {
                Label("Replying in Thread (\(chain.count) level\(chain.count == 1 ? "" : "s"))", systemImage: "arrow.turn.down.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(accent)
                Spacer()
                Button("Reply to Post Instead") {
                    state.selectCommentForReply(nil, highlightOnPage: false)
                }
                .buttonStyle(.link)
                .font(.caption2)
            }

            ForEach(Array(chain.enumerated()), id: \.element.id) { idx, node in
                let isTarget = idx == chain.count - 1
                HStack(alignment: .top, spacing: 6) {
                    Rectangle()
                        .fill(isTarget ? accent : Color.secondary.opacity(0.35))
                        .frame(width: 2)
                        .padding(.leading, CGFloat(min(idx, 3)) * 8)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 4) {
                            Text(node.displayAuthor)
                                .font(.caption2.weight(isTarget ? .bold : .semibold))
                                .foregroundStyle(isTarget ? .primary : .secondary)
                            if node.isOP {
                                Text("OP")
                                    .font(.system(size: 8.5, weight: .bold))
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 0.5)
                                    .background(Color.blue.opacity(0.18), in: Capsule())
                                    .foregroundStyle(.blue)
                            }
                            if isTarget {
                                Text("TARGET")
                                    .font(.system(size: 8.5, weight: .bold))
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 0.5)
                                    .background(accent.opacity(0.20), in: Capsule())
                                    .foregroundStyle(accent)
                            }
                            Spacer()
                            if !node.score.isEmpty {
                                Text(node.score)
                                    .font(.system(size: 9.5))
                                    .foregroundStyle(.tertiary)
                            }
                        }
                        Text(node.body)
                            .font(.caption2)
                            .foregroundStyle(isTarget ? .primary : .secondary)
                            .lineLimit(isTarget ? 4 : 2)
                    }
                }
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(accent.opacity(0.07), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(accent.opacity(0.25), lineWidth: 0.75))
    }

    private func commentThreadBrowser(accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                withAnimation(.easeInOut(duration: 0.15)) {
                    showThreadTree.toggle()
                }
            } label: {
                HStack {
                    Image(systemName: showThreadTree ? "chevron.down" : "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text("Comment Tree (\(state.extractedContext.commentNodes.count))")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.primary)
                    Spacer()
                    Text(state.selectedCommentId == nil ? "Targeting Post" : "Click any comment")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if showThreadTree {
                HStack(spacing: 5) {
                    Image(systemName: "magnifyingglass")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                    TextField("Filter comments or authors...", text: $commentSearchText)
                        .textFieldStyle(.plain)
                        .font(.caption)
                    if !commentSearchText.isEmpty {
                        Button {
                            commentSearchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.primary.opacity(0.08)))

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 4) {
                        ForEach(filteredComments) { node in
                            let isSelected = state.selectedCommentId == node.id
                            let isAncestor = selectedAncestorIds.contains(node.id)
                            let indent = CGFloat(min(node.depth, 5)) * 12

                            Button {
                                if isSelected {
                                    state.selectCommentForReply(nil, highlightOnPage: false)
                                } else {
                                    state.selectCommentForReply(node, highlightOnPage: true)
                                }
                            } label: {
                                HStack(alignment: .top, spacing: 5) {
                                    if node.depth > 0 {
                                        Rectangle()
                                            .fill(isAncestor || isSelected ? accent.opacity(0.6) : Color.primary.opacity(0.12))
                                            .frame(width: 2)
                                            .padding(.leading, indent)
                                    }

                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack(spacing: 4) {
                                            Text(node.displayAuthor)
                                                .font(.system(size: 11, weight: isSelected ? .bold : .semibold))
                                                .foregroundStyle(isSelected ? accent : .primary)
                                            if node.isOP {
                                                Text("OP")
                                                    .font(.system(size: 8.5, weight: .bold))
                                                    .padding(.horizontal, 4)
                                                    .background(Color.blue.opacity(0.16), in: Capsule())
                                                    .foregroundStyle(.blue)
                                            }
                                            if isAncestor {
                                                Text("parent")
                                                    .font(.system(size: 8.5, weight: .medium))
                                                    .foregroundStyle(.secondary)
                                            }
                                            Spacer()
                                            if !node.score.isEmpty {
                                                Text(node.score)
                                                    .font(.system(size: 9.5))
                                                    .foregroundStyle(.tertiary)
                                            }
                                            if !node.timestamp.isEmpty {
                                                Text(node.timestamp)
                                                    .font(.system(size: 9.5))
                                                    .foregroundStyle(.tertiary)
                                            }
                                        }
                                        Text(node.body)
                                            .font(.caption2)
                                            .foregroundStyle(isSelected ? .primary : .secondary)
                                            .lineLimit(2)
                                            .multilineTextAlignment(.leading)
                                    }
                                }
                                .padding(.horizontal, 6)
                                .padding(.vertical, 5)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 6)
                                        .fill(
                                            isSelected ? accent.opacity(0.14)
                                                : (isAncestor ? accent.opacity(0.05) : Color.primary.opacity(0.025))
                                        )
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6)
                                        .stroke(isSelected ? accent.opacity(0.45) : Color.clear, lineWidth: 0.75)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxHeight: 210)
            }
        }
    }

    // MARK: - New Post Context & Channel/Post Basis Card

    private var newPostContextCard: some View {
        let accent = Color(hex: state.activePlatform.accentHex)

        return SectionCard {
            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    Label("Post Source", systemImage: "sparkles.rectangle.stack")
                        .font(.caption.weight(.semibold))
                    Spacer()
                    Toggle("Manual", isOn: $state.useManualContext)
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                        .font(.caption2)
                }

                TextField("Target Channel / Community (e.g. r/OpenAI, owner/repo)", text: $state.communityOverride)
                    .textFieldStyle(.roundedBorder)
                    .font(.caption)

                if state.useManualContext {
                    TextEditor(text: $state.manualContext)
                        .font(.system(size: 12))
                        .frame(minHeight: 84, maxHeight: 150)
                        .scrollContentBackground(.hidden)
                        .padding(6)
                        .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.primary.opacity(0.10)))
                } else {
                    Picker("Basis", selection: $state.newPostBasis) {
                        ForEach(NewPostBasis.allCases) { basis in
                            Text(basis.displayName).tag(basis)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .controlSize(.small)

                    HStack(spacing: 6) {
                        Button {
                            Task { await state.extractActivePageContext() }
                        } label: {
                            Label("Read Channel / Page", systemImage: "arrow.triangle.2.circlepath")
                                .font(.caption2)
                        }
                        .controlSize(.small)
                        .disabled(state.browser.activeTab.isNewTabPage)

                        Button {
                            Task { await state.togglePagePicker(mode: "post") }
                        } label: {
                            Label(
                                state.isPagePickerActive ? "Cancel Pick" : "Pick Post on Page",
                                systemImage: state.isPagePickerActive ? "xmark.circle.fill" : "cursorarrow.click.2"
                            )
                            .font(.caption2.weight(.medium))
                        }
                        .controlSize(.small)
                        .disabled(state.browser.activeTab.isNewTabPage)

                        Spacer()
                    }

                    if state.newPostBasis == .channel {
                        VStack(alignment: .leading, spacing: 5) {
                            if !state.extractedContext.communityDescription.isEmpty {
                                Text(state.extractedContext.communityDescription)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(3)
                            }
                            HStack(spacing: 8) {
                                if !state.extractedContext.feedPosts.isEmpty {
                                    Text("\(state.extractedContext.feedPosts.count) recent channel posts loaded")
                                        .font(.caption2)
                                        .foregroundStyle(accent)
                                }
                                if !state.extractedContext.communityRules.isEmpty {
                                    Text("· \(state.extractedContext.communityRules.count) rules")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            if !state.extractedContext.feedPosts.isEmpty {
                                Button(showChannelFeedPicker ? "Hide channel posts" : "Pick a channel post to react to...") {
                                    withAnimation(.easeInOut(duration: 0.15)) {
                                        showChannelFeedPicker.toggle()
                                    }
                                }
                                .buttonStyle(.link)
                                .font(.caption2)

                                if showChannelFeedPicker {
                                    ScrollView {
                                        VStack(alignment: .leading, spacing: 4) {
                                            ForEach(state.extractedContext.feedPosts) { post in
                                                Button {
                                                    state.selectedFeedPostId = post.id
                                                    state.newPostBasis = .post
                                                    showChannelFeedPicker = false
                                                } label: {
                                                    VStack(alignment: .leading, spacing: 2) {
                                                        Text(post.title)
                                                            .font(.caption2.weight(.medium))
                                                            .foregroundStyle(.primary)
                                                            .lineLimit(2)
                                                            .multilineTextAlignment(.leading)
                                                        HStack(spacing: 6) {
                                                            if !post.flair.isEmpty {
                                                                Text(post.flair)
                                                                    .font(.system(size: 9.5))
                                                                    .foregroundStyle(accent)
                                                            }
                                                            if !post.score.isEmpty {
                                                                Text(post.score)
                                                                    .font(.system(size: 9.5))
                                                                    .foregroundStyle(.tertiary)
                                                            }
                                                        }
                                                    }
                                                    .padding(6)
                                                    .frame(maxWidth: .infinity, alignment: .leading)
                                                    .background(Color.primary.opacity(0.03), in: RoundedRectangle(cornerRadius: 6))
                                                }
                                                .buttonStyle(.plain)
                                            }
                                        }
                                    }
                                    .frame(maxHeight: 150)
                                }
                            } else if !state.extractedContext.hasContent {
                                Text("Browse to any subreddit, HN frontpage, or GitHub repo and click Read Channel / Page to capture its vibe.")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    } else if state.newPostBasis == .post {
                        if let picked = state.selectedFeedPost {
                            HStack(alignment: .top, spacing: 6) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Inspired by Selected Post")
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(accent)
                                    Text(picked.title)
                                        .font(.caption.weight(.medium))
                                        .lineLimit(3)
                                    if !picked.author.isEmpty {
                                        Text("by \(picked.author)")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                Button {
                                    state.selectedFeedPostId = nil
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.caption2)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(7)
                            .background(accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 7))
                        } else if !state.extractedContext.title.isEmpty {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Inspired by Open Post")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(accent)
                                Text(state.extractedContext.title)
                                    .font(.caption.weight(.medium))
                                    .lineLimit(2)
                                if !state.extractedContext.commentNodes.isEmpty {
                                    Text("Includes \(min(5, state.extractedContext.commentNodes.count)) discussion themes from comments")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .padding(7)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(accent.opacity(0.07), in: RoundedRectangle(cornerRadius: 7))
                        } else {
                            Text("Open a post or click Pick Post on Page to use it as inspiration for a standalone new post.")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        Text("Drafting from scratch for \(state.communityOverride.isEmpty ? state.activePlatform.name : state.communityOverride).")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    // MARK: - New Post Topic & Format Selector Card

    private var newPostTopicCard: some View {
        let accent = Color(hex: state.activePlatform.accentHex)

        return SectionCard {
            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    Label("Topic & Format", systemImage: "lightbulb.fill")
                        .font(.caption.weight(.semibold))
                    Spacer()
                    Button {
                        state.suggestPostTopics()
                    } label: {
                        HStack(spacing: 4) {
                            if state.isSuggestingTopics {
                                ProgressView()
                                    .controlSize(.mini)
                            } else {
                                Image(systemName: "sparkles")
                            }
                            Text(state.isSuggestingTopics ? "Thinking..." : "Suggest Topics")
                                .font(.caption2.weight(.semibold))
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(state.isSuggestingTopics)
                    .help("Generate 5 topic ideas tailored to this channel or open post")
                }

                TextField("Topic or working title (optional — or pick a suggestion below)", text: $state.postTopic)
                    .textFieldStyle(.roundedBorder)
                    .font(.caption)

                FlowLayout(spacing: 5) {
                    ForEach(PostFormat.allCases) { format in
                        let selected = state.selectedPostFormat == format
                        Button {
                            state.selectedPostFormat = selected ? nil : format
                        } label: {
                            Text(format.displayName)
                                .font(.system(size: 10.5, weight: selected ? .semibold : .regular))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3.5)
                                .background(
                                    Capsule()
                                        .fill(selected ? accent.opacity(0.20) : Color.primary.opacity(0.05))
                                )
                                .overlay(
                                    Capsule()
                                        .stroke(selected ? accent.opacity(0.55) : Color.clear, lineWidth: 0.75)
                                )
                                .foregroundStyle(selected ? accent : .primary)
                        }
                        .buttonStyle(.plain)
                    }
                }

                if !state.suggestedTopics.isEmpty {
                    Divider()
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text("Suggested Topics (click to apply)")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button("Clear") {
                                state.suggestedTopics.removeAll()
                            }
                            .buttonStyle(.link)
                            .font(.caption2)
                        }

                        ForEach(state.suggestedTopics) { suggestion in
                            let isChosen = state.postTopic == suggestion.title
                            Button {
                                state.applyTopicSuggestion(suggestion)
                            } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(alignment: .top, spacing: 6) {
                                        Text(suggestion.title)
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(.primary)
                                            .multilineTextAlignment(.leading)
                                        Spacer(minLength: 4)
                                        Text(suggestion.format)
                                            .font(.system(size: 9.5, weight: .medium))
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 1)
                                            .background(accent.opacity(0.14), in: Capsule())
                                            .foregroundStyle(accent)
                                    }
                                    if !suggestion.angle.isEmpty {
                                        Text(suggestion.angle)
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                            .multilineTextAlignment(.leading)
                                    }
                                }
                                .padding(7)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 7)
                                        .fill(isChosen ? accent.opacity(0.12) : Color.primary.opacity(0.03))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7)
                                        .stroke(isChosen ? accent.opacity(0.45) : Color.primary.opacity(0.06), lineWidth: 0.75)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Persona & Tones

    private var voiceCard: some View {
        SectionCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Persona", systemImage: "person.wave.2")
                        .font(.caption.weight(.semibold))
                    Spacer()
                    Picker("Persona", selection: $state.selectedPersonaId) {
                        ForEach(Persona.builtInPersonas) { persona in
                            Text(persona.name).tag(persona.id)
                        }
                    }
                    .labelsHidden()
                    .controlSize(.small)
                    .frame(maxWidth: 190)
                }

                Text(state.activePersona.summary)
                    .font(.caption2)
                    .foregroundStyle(.secondary)

                Divider()

                Text("Tones")
                    .font(.caption.weight(.semibold))

                FlowLayout(spacing: 5) {
                    ForEach(Persona.availableTones, id: \.self) { tone in
                        let selected = state.selectedTones.contains(tone)
                        Button {
                            state.toggleTone(tone)
                        } label: {
                            Text(tone)
                                .font(.system(size: 11, weight: selected ? .semibold : .regular))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(
                                    Capsule()
                                        .fill(selected ? Color.accentColor : Color.primary.opacity(0.06))
                                )
                                .foregroundStyle(selected ? .white : .primary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: - Steering Prompt

    private var steeringCard: some View {
        SectionCard {
            VStack(alignment: .leading, spacing: 8) {
                Label("Steering Prompt", systemImage: "sparkles")
                    .font(.caption.weight(.semibold))

                ZStack(alignment: .topLeading) {
                    if state.steeringPrompt.isEmpty {
                        Text(state.draftKind == .reply
                             ? "Optional: what point, personal detail, or reaction should your reply make?"
                             : "Optional: key details, examples, or personal experience to include in the post?")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .allowsHitTesting(false)
                    }
                    TextEditor(text: $state.steeringPrompt)
                        .font(.system(size: 12.5))
                        .frame(minHeight: 68, maxHeight: 130)
                        .scrollContentBackground(.hidden)
                        .padding(4)
                }
                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.primary.opacity(0.10)))

                HStack(spacing: 12) {
                    Toggle("2-Pass Humanize", isOn: $state.twoPassHumanize)
                        .font(.caption2)
                        .controlSize(.mini)
                    Toggle("Scrub Artifacts", isOn: $state.scrubArtifacts)
                        .font(.caption2)
                        .controlSize(.mini)
                    Spacer()
                }

                HStack(spacing: 6) {
                    Circle()
                        .fill(state.detectedAgyPath != nil ? Color.green : Color.orange)
                        .frame(width: 6, height: 6)
                    Text(state.settings.selectedModel)
                        .font(.caption2.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer()
                    Button("Settings") {
                        state.showSettingsSheet = true
                    }
                    .buttonStyle(.link)
                    .font(.caption2)
                }
            }
        }
    }

    // MARK: - Generate CTA

    private var generateButtonRow: some View {
        HStack(spacing: 8) {
            if state.isGenerating {
                Button {
                    state.cancelGeneration()
                } label: {
                    HStack(spacing: 6) {
                        ProgressView()
                            .controlSize(.small)
                        Text(phaseLabel)
                            .font(.system(size: 12.5, weight: .semibold))
                        Spacer()
                        Text("Cancel")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
            } else {
                Button {
                    state.startGeneration()
                } label: {
                    Label(generateButtonTitle, systemImage: "wand.and.stars")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color(hex: state.activePlatform.accentHex))
                .controlSize(.large)
                .keyboardShortcut(.return, modifiers: .command)
            }
        }
    }

    private var generateButtonTitle: String {
        if state.draftKind == .newPost {
            return "Generate New Post Drafts"
        }
        if let target = state.selectedComment {
            return "Generate Reply to \(target.displayAuthor)"
        }
        return "Generate Reply Drafts"
    }

    private var phaseLabel: String {
        switch state.generationPhase {
        case .idle: return ""
        case .drafting: return "Pass 1: Drafting 3 angles..."
        case .humanizing: return "Pass 2: Humanizing prose..."
        case .scoring: return "Scrubbing & scoring..."
        }
    }

    // MARK: - Output Studio

    private var outputCard: some View {
        SectionCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Draft Studio", systemImage: "doc.richtext")
                        .font(.caption.weight(.semibold))
                    Spacer()
                    if let report = state.currentHumanityReport {
                        HumanityBadge(report: report)
                    }
                }

                if state.generatedAlternates.count > 1 {
                    HStack(spacing: 5) {
                        ForEach(Array(state.generatedAlternates.enumerated()), id: \.element.id) { idx, alt in
                            let selected = idx == state.selectedAlternateIndex
                            Button {
                                state.selectAlternate(index: idx)
                            } label: {
                                Text(alt.label)
                                    .font(.system(size: 11, weight: selected ? .semibold : .regular))
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4)
                                    .frame(maxWidth: .infinity)
                                    .background(
                                        RoundedRectangle(cornerRadius: 6)
                                            .fill(selected ? Color(hex: state.activePlatform.accentHex).opacity(0.18) : Color.primary.opacity(0.05))
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 6)
                                            .stroke(selected ? Color(hex: state.activePlatform.accentHex).opacity(0.55) : Color.clear, lineWidth: 1)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                if state.draftKind == .newPost {
                    TextField(
                        "Post title",
                        text: Binding(
                            get: { state.editableTitle },
                            set: { state.updateEditableTitle($0) }
                        )
                    )
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12.5, weight: .semibold))
                }

                TextEditor(
                    text: Binding(
                        get: { state.editableBody },
                        set: { state.updateEditableBody($0) }
                    )
                )
                .font(.system(size: 12.5))
                .frame(minHeight: 140, maxHeight: 280)
                .scrollContentBackground(.hidden)
                .padding(6)
                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.primary.opacity(0.10)))

                HStack(spacing: 8) {
                    Text("\(state.editableBody.count) chars")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                    if let meta = state.lastGenerationMeta {
                        Text("· \(meta)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    Button("Scrub") {
                        state.scrubCurrentDraft()
                    }
                    .buttonStyle(.link)
                    .font(.caption2)
                }

                HStack(spacing: 6) {
                    Button {
                        Task { await state.insertIntoActivePage(state.editableBody) }
                    } label: {
                        Label("Insert", systemImage: "arrow.down.doc.fill")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)

                    Button {
                        let text = state.draftKind == .newPost && !state.editableTitle.isEmpty
                            ? "\(state.editableTitle)\n\n\(state.editableBody)"
                            : state.editableBody
                        state.copyText(text)
                    } label: {
                        Label("Copy", systemImage: "doc.on.doc")
                            .font(.caption.weight(.medium))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button {
                        state.saveCurrentDraft()
                    } label: {
                        Label("Save", systemImage: "bookmark.fill")
                            .font(.caption.weight(.medium))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Spacer()
                }
            }
        }
    }
}
