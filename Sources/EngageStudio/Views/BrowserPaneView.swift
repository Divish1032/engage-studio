import AppKit
import SwiftUI
import WebKit

/// Hosts the active tab's WKWebView without tearing down inactive tabs,
/// preserving scroll position, video playback, and form state across tab switches.
final class MultiTabWebViewHost: NSView {
    private var currentWebView: WKWebView?

    func display(webView: WKWebView) {
        guard currentWebView !== webView else { return }
        currentWebView?.removeFromSuperview()
        webView.frame = bounds
        webView.autoresizingMask = [.width, .height]
        addSubview(webView)
        currentWebView = webView
    }
}

struct WebViewContainer: NSViewRepresentable {
    let webView: WKWebView

    func makeNSView(context: Context) -> MultiTabWebViewHost {
        let host = MultiTabWebViewHost()
        host.display(webView: webView)
        return host
    }

    func updateNSView(_ nsView: MultiTabWebViewHost, context: Context) {
        nsView.display(webView: webView)
    }
}

struct BrowserPaneView: View {
    @Bindable var state: AppState
    @FocusState private var isFindFieldFocused: Bool
    @FocusState private var isNewTabSearchFocused: Bool
    @State private var newTabQuery = ""
    @State private var newTabHighlightIndex: Int?
    @State private var showNewTabSuggestions = false
    @State private var hideNewTabSuggestionsTask: Task<Void, Never>?
    @State private var confirmClearHistory = false

    private static let relativeFormatter: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .abbreviated
        return f
    }()

    private var newTabSuggestions: [HistoryEntry] {
        state.browser.history.suggestions(for: newTabQuery, limit: 7)
    }

    var body: some View {
        VStack(spacing: 0) {
            tabStrip
            progressBar
            Divider()

            ZStack(alignment: .topTrailing) {
                if state.browser.activeTab.isNewTabPage {
                    newTabPage
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    WebViewContainer(webView: state.browser.activeTab.webView)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }

                if state.browser.showFindBar && !state.browser.activeTab.isNewTabPage {
                    findBar
                        .padding(10)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }

                VStack(spacing: 6) {
                    if let downloadMsg = state.browser.activeDownloadMessage {
                        HStack(spacing: 8) {
                            ProgressView()
                                .controlSize(.small)
                            Text(downloadMsg)
                                .font(.caption.weight(.medium))
                            Spacer()
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.accentColor.opacity(0.3)))
                    }

                    if let error = state.browser.lastNavigationError {
                        HStack(spacing: 8) {
                            Image(systemName: error.hasPrefix("Blocked") ? "shield.fill" : "wifi.exclamationmark")
                                .foregroundStyle(error.hasPrefix("Blocked") ? .green : .orange)
                            Text(error)
                                .font(.caption)
                                .lineLimit(2)
                            Spacer()
                            if !error.hasPrefix("Blocked") {
                                Button("Retry") {
                                    state.browser.reload()
                                }
                                .controlSize(.small)
                            }
                            Button("Dismiss") {
                                state.browser.lastNavigationError = nil
                            }
                            .buttonStyle(.plain)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.orange.opacity(0.35)))
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .allowsHitTesting(state.browser.lastNavigationError != nil || state.browser.activeDownloadMessage != nil)
            }
            .animation(.easeOut(duration: 0.16), value: state.browser.showFindBar)
        }
        .onChange(of: state.browser.showFindBar) { _, isVisible in
            if isVisible {
                isFindFieldFocused = true
            }
        }
    }

    // MARK: - Compact Tab Strip (Row 2)

    private var tabStrip: some View {
        HStack(spacing: 6) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(state.browser.tabs) { tab in
                        tabChip(tab)
                    }
                }
                .padding(.vertical, 5)
            }

            Button {
                state.browser.createNewTab(switchToTab: true)
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .help("New Tab (⌘T)")
        }
        .padding(.horizontal, 10)
        .frame(height: 40)
        .background(Color(nsColor: .underPageBackgroundColor).opacity(0.75))
    }

    private func tabChip(_ tab: BrowserTab) -> some View {
        let isActive = tab.id == state.browser.activeTabId
        return HStack(spacing: 7) {
            if tab.isLoading {
                ProgressView()
                    .controlSize(.mini)
                    .frame(width: 14, height: 14)
            } else {
                Image(systemName: iconForTab(tab))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(isActive ? Color.accentColor : Color.secondary)
                    .frame(width: 14, height: 14)
            }

            Text(tab.displayTitle)
                .font(.system(size: 12.5, weight: isActive ? .semibold : .regular))
                .foregroundStyle(isActive ? .primary : .secondary)
                .lineLimit(1)
                .frame(minWidth: 60, maxWidth: 210, alignment: .leading)

            Button {
                state.browser.closeTab(tab.id)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 17, height: 17)
                    .background(Circle().fill(Color.primary.opacity(isActive ? 0.09 : 0.04)))
            }
            .buttonStyle(.plain)
            .help("Close Tab (⌘W)")
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 5.5)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isActive ? Color(nsColor: .windowBackgroundColor) : Color.primary.opacity(0.03))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(isActive ? Color.primary.opacity(0.14) : Color.primary.opacity(0.05), lineWidth: 0.75)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            state.browser.selectTab(tab.id)
        }
        .contextMenu {
            Button("New Tab") { state.browser.createNewTab(switchToTab: true) }
            Button("Duplicate Tab") { state.browser.duplicateTab(tab.id) }
            if !tab.isNewTabPage {
                Button("Reload Tab") { state.browser.reloadTab(tab.id) }
            }
            Divider()
            Button("Close Tab") { state.browser.closeTab(tab.id) }
            if state.browser.tabs.count > 1 {
                Button("Close Other Tabs") { state.browser.closeOtherTabs(keeping: tab.id) }
            }
            if !state.browser.closedTabURLs.isEmpty {
                Divider()
                Button("Reopen Closed Tab") { state.browser.reopenClosedTab() }
            }
        }
    }

    private func iconForTab(_ tab: BrowserTab) -> String {
        if tab.isNewTabPage { return "square.grid.2x2" }
        if let url = URL(string: tab.currentURLString) {
            if let host = url.host?.lowercased(), host.contains("youtube") || host.contains("youtu.be") {
                return "play.rectangle.fill"
            }
            if let matched = state.platforms.first(where: { $0.isEnabled && $0.matches(url: url) }) {
                return matched.symbolName
            }
        }
        return "globe"
    }

    // MARK: - Find in Page Bar

    private var findBar: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.caption)
                .foregroundStyle(.secondary)

            TextField("Find in page", text: Binding(
                get: { state.browser.findQuery },
                set: {
                    state.browser.findQuery = $0
                    state.browser.findNext()
                }
            ))
            .textFieldStyle(.plain)
            .font(.system(size: 12))
            .frame(width: 180)
            .focused($isFindFieldFocused)
            .onSubmit {
                state.browser.findNext()
            }

            Button { state.browser.findPrevious() } label: {
                Image(systemName: "chevron.up").font(.caption)
            }
            .buttonStyle(.borderless)
            .help("Previous Match")

            Button { state.browser.findNext() } label: {
                Image(systemName: "chevron.down").font(.caption)
            }
            .buttonStyle(.borderless)
            .help("Next Match")

            Button {
                state.browser.showFindBar = false
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(Color.primary.opacity(0.14)))
        .shadow(color: .black.opacity(0.12), radius: 6, y: 2)
    }

    // MARK: - New Tab Start Page

    private var newTabPage: some View {
        let quickLinks: [(name: String, url: String, host: String)] = [
            ("YouTube", "https://www.youtube.com", "youtube.com"),
            ("Reddit", "https://www.reddit.com", "reddit.com"),
            ("Hacker News", "https://news.ycombinator.com", "news.ycombinator.com"),
            ("X / Twitter", "https://x.com", "x.com"),
            ("GitHub", "https://github.com", "github.com"),
            ("LinkedIn", "https://www.linkedin.com", "linkedin.com"),
            ("Wikipedia", "https://en.wikipedia.org", "en.wikipedia.org"),
            ("Google", "https://www.google.com", "google.com")
        ]
        let mostVisited = state.browser.history.mostVisitedSites(limit: 8)
        let recentSites = state.browser.history.recentSites(limit: 8)

        return ScrollView {
            VStack(spacing: 26) {
                Spacer(minLength: 32)

                VStack(spacing: 6) {
                    Text("New Tab")
                        .font(.system(size: 26, weight: .bold))
                    Text("Search your history or the web, jump back into recent pages, or browse freely.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                // Search bar with live history autocomplete
                VStack(spacing: 6) {
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 14))
                            .foregroundStyle(.secondary)
                        TextField("Search Google, URL, or history...", text: $newTabQuery)
                            .textFieldStyle(.plain)
                            .font(.system(size: 14.5))
                            .focused($isNewTabSearchFocused)
                            .onKeyPress(.downArrow) {
                                moveNewTabHighlight(delta: 1)
                                return .handled
                            }
                            .onKeyPress(.upArrow) {
                                moveNewTabHighlight(delta: -1)
                                return .handled
                            }
                            .onKeyPress(.escape) {
                                showNewTabSuggestions = false
                                newTabHighlightIndex = nil
                                isNewTabSearchFocused = false
                                return .handled
                            }
                            .onSubmit {
                                submitNewTabSearch()
                            }
                        if !newTabQuery.isEmpty {
                            Button {
                                newTabQuery = ""
                                newTabHighlightIndex = nil
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)

                            Button("Go") {
                                submitNewTabSearch()
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(isNewTabSearchFocused ? Color.accentColor.opacity(0.6) : Color.primary.opacity(0.12), lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(0.06), radius: 8, y: 2)

                    if showNewTabSuggestions && (!newTabQuery.isEmpty || !newTabSuggestions.isEmpty) {
                        HistorySuggestionsDropdown(
                            query: newTabQuery,
                            suggestions: newTabSuggestions,
                            highlightedIndex: newTabHighlightIndex,
                            platforms: state.platforms,
                            onSelectURL: { target in
                                hideNewTabSuggestionsTask?.cancel()
                                showNewTabSuggestions = false
                                newTabHighlightIndex = nil
                                newTabQuery = ""
                                state.browser.load(urlString: target)
                            },
                            onRemoveEntry: { entry in
                                state.browser.history.removeEntry(id: entry.id)
                            },
                            onClearHistory: {
                                confirmClearHistory = true
                            }
                        )
                        .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
                .frame(maxWidth: 600)
                .onChange(of: isNewTabSearchFocused) { _, focused in
                    if focused {
                        hideNewTabSuggestionsTask?.cancel()
                        showNewTabSuggestions = !newTabQuery.isEmpty
                    } else {
                        hideNewTabSuggestionsTask?.cancel()
                        hideNewTabSuggestionsTask = Task { @MainActor in
                            try? await Task.sleep(nanoseconds: 160_000_000)
                            guard !Task.isCancelled else { return }
                            if !isNewTabSearchFocused {
                                showNewTabSuggestions = false
                                newTabHighlightIndex = nil
                            }
                        }
                    }
                }
                .onChange(of: newTabQuery) { _, updated in
                    newTabHighlightIndex = nil
                    if isNewTabSearchFocused {
                        showNewTabSuggestions = !updated.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    }
                }

                // Section 1: Most Used / Quick Start (up to 8)
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label(
                            mostVisited.isEmpty ? "Quick Start" : "Most Visited",
                            systemImage: mostVisited.isEmpty ? "sparkles" : "star.fill"
                        )
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.primary)
                        Spacer()
                        if !mostVisited.isEmpty {
                            Text("\(mostVisited.count) sites")
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                        }
                    }

                    if mostVisited.isEmpty {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 120, maximum: 150), spacing: 12)], spacing: 12) {
                            ForEach(quickLinks, id: \.name) { item in
                                quickTile(name: item.name, host: item.host, url: item.url, subtitle: nil)
                            }
                        }
                    } else {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 120, maximum: 150), spacing: 12)], spacing: 12) {
                            ForEach(mostVisited) { site in
                                quickTile(
                                    name: site.displayName,
                                    host: site.host,
                                    url: site.url,
                                    subtitle: "\(site.totalVisits) visit\(site.totalVisits == 1 ? "" : "s")",
                                    onRemove: { state.browser.history.removeHost(site.host) }
                                )
                            }
                        }
                    }
                }
                .frame(maxWidth: 680)

                // Section 2: Recently Used (up to 8)
                if !recentSites.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label("Recently Used", systemImage: "clock.fill")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.primary)
                            Spacer()
                            Button("Clear History") {
                                confirmClearHistory = true
                            }
                            .buttonStyle(.link)
                            .font(.caption)
                        }

                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 260, maximum: 340), spacing: 10)], spacing: 10) {
                            ForEach(recentSites) { entry in
                                recentRowCard(entry)
                            }
                        }
                    }
                    .frame(maxWidth: 680)
                }

                HStack(spacing: 14) {
                    Label(
                        state.browser.contentBlockerActive
                            ? "Ad Accelerator v\(state.browser.adAcceleratorVersion) · \(state.browser.loadedNetworkRuleCount.formatted()) rules"
                            : "Blocker paused",
                        systemImage: state.browser.contentBlockerActive ? "shield.checkered" : "shield.slash"
                    )
                    .font(.caption)
                    .foregroundStyle(state.browser.contentBlockerActive ? .green : .secondary)

                    Text("·")
                        .foregroundStyle(.tertiary)

                    Label("⌘T New Tab  ·  ⌘L Search History  ·  ⌘⇧I Toggle Studio", systemImage: "keyboard")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 4)

                Spacer(minLength: 32)
            }
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .confirmationDialog("Clear Browsing History?", isPresented: $confirmClearHistory, titleVisibility: .visible) {
            Button("Clear History", role: .destructive) {
                state.browser.history.clearAll()
                state.showToast("Cleared browsing history")
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes all saved URLs, Most Visited, and Recently Used entries from history.json.")
        }
    }

    private func quickTile(
        name: String,
        host: String,
        url: String,
        subtitle: String?,
        onRemove: (() -> Void)? = nil
    ) -> some View {
        Button {
            state.browser.load(urlString: url)
        } label: {
            VStack(spacing: 8) {
                SiteMonogramIcon(host: host, platforms: state.platforms, size: 44)
                VStack(spacing: 2) {
                    Text(name)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    if let subtitle {
                        Text(subtitle)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor).opacity(0.75))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Color.primary.opacity(0.08), lineWidth: 0.75)
            )
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Open in Current Tab") { state.browser.load(urlString: url) }
            Button("Open in New Tab") { state.browser.createNewTab(urlString: url, switchToTab: true) }
            Button("Copy URL") { BrowserController.copyToClipboard(url) }
            if let onRemove {
                Divider()
                Button("Remove from Most Visited", role: .destructive) { onRemove() }
            }
        }
    }

    private func recentRowCard(_ entry: HistoryEntry) -> some View {
        Button {
            state.browser.load(urlString: entry.url)
        } label: {
            HStack(spacing: 10) {
                SiteMonogramIcon(host: entry.host, platforms: state.platforms, size: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.displayTitle)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    HStack(spacing: 5) {
                        Text(entry.host)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Text("·")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                        Text(Self.relativeFormatter.localizedString(for: entry.lastVisitedAt, relativeTo: Date()))
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                }
                Spacer(minLength: 4)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor).opacity(0.75))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(Color.primary.opacity(0.08), lineWidth: 0.75)
            )
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Open in Current Tab") { state.browser.load(urlString: entry.url) }
            Button("Open in New Tab") { state.browser.createNewTab(urlString: entry.url, switchToTab: true) }
            Button("Copy URL") { BrowserController.copyToClipboard(entry.url) }
            Divider()
            Button("Remove from History", role: .destructive) {
                state.browser.history.removeEntry(id: entry.id)
            }
        }
    }

    private func moveNewTabHighlight(delta: Int) {
        let count = newTabSuggestions.count
        guard count > 0 else { return }
        showNewTabSuggestions = true
        if let idx = newTabHighlightIndex {
            let next = idx + delta
            if next < 0 { newTabHighlightIndex = nil }
            else if next >= count { newTabHighlightIndex = count - 1 }
            else { newTabHighlightIndex = next }
        } else {
            newTabHighlightIndex = delta > 0 ? 0 : count - 1
        }
    }

    private func submitNewTabSearch() {
        if let idx = newTabHighlightIndex, newTabSuggestions.indices.contains(idx) {
            let chosen = newTabSuggestions[idx].url
            showNewTabSuggestions = false
            newTabHighlightIndex = nil
            newTabQuery = ""
            state.browser.load(urlString: chosen)
        } else {
            let target = newTabQuery
            showNewTabSuggestions = false
            newTabHighlightIndex = nil
            newTabQuery = ""
            state.browser.load(urlString: target)
        }
    }

    private var progressBar: some View {
        GeometryReader { geo in
            if state.browser.isLoading {
                Rectangle()
                    .fill(Color(hex: state.activePlatform.accentHex))
                    .frame(width: geo.size.width * max(0.08, state.browser.estimatedProgress), height: 2)
                    .animation(.easeOut(duration: 0.2), value: state.browser.estimatedProgress)
            } else {
                Color.clear
            }
        }
        .frame(height: 2)
    }
}

struct AdAcceleratorPopoverView: View {
    @Bindable var state: AppState

    var body: some View {
        let host = state.browser.currentHost
        let hostAllowlisted = !host.isEmpty && state.browser.isHostAllowlisted(host)
        let activeForSite = state.browser.contentBlockerActive && !hostAllowlisted

        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Label("Ad Accelerator", systemImage: activeForSite ? "shield.checkered" : "shield.slash")
                        .font(.headline)
                        .foregroundStyle(activeForSite ? .green : .secondary)
                    Text("v\(state.browser.adAcceleratorVersion) · native WebKit engine")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
                Spacer()
                Toggle("", isOn: Binding(
                    get: { state.browser.contentBlockerActive },
                    set: { state.browser.setContentBlockerEnabled($0) }
                ))
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
            }

            VStack(alignment: .leading, spacing: 3) {
                Text("\(state.browser.loadedNetworkRuleCount.formatted()) network rules · \(state.browser.loadedThreatDomainCount.formatted()) threat/popup domains")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if state.browser.loadedCosmeticCount > 0 {
                    Text("\(state.browser.loadedCosmeticCount.formatted()) cosmetic selectors + site compatibility")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Label("Apple Safe Browsing warning: On", systemImage: "checkmark.shield.fill")
                    .font(.caption2)
                    .foregroundStyle(.green)
            }

            Divider()

            VStack(alignment: .leading, spacing: 7) {
                Toggle("Cosmetic & Anti-Adblock Compatibility", isOn: Binding(
                    get: { state.browser.cosmeticsEnabled },
                    set: { state.browser.setCosmeticsEnabled($0) }
                ))
                .font(.caption)
                .controlSize(.small)

                Toggle("Video Ad Assist (Skip / Speed Up)", isOn: Binding(
                    get: { state.browser.videoAccelEnabled },
                    set: { state.browser.setVideoAccelEnabled($0) }
                ))
                .font(.caption)
                .controlSize(.small)

                if state.browser.videoAccelEnabled {
                    HStack(spacing: 8) {
                        Text("Speed")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Picker("Speed", selection: Binding(
                            get: { state.browser.videoAccelSpeed },
                            set: { state.browser.setVideoAccelSpeed($0) }
                        )) {
                            ForEach(BrowserController.availableVideoSpeeds, id: \.self) { speed in
                                Text("\(speed)×").tag(speed)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .controlSize(.mini)
                    }

                    Toggle("Prefer skip button before speeding up", isOn: Binding(
                        get: { state.browser.videoPreferSkip },
                        set: { state.browser.setVideoPreferSkip($0) }
                    ))
                    .font(.caption2)
                    .controlSize(.mini)
                }

                if !state.browser.activeTab.adAcceleratorStatus.isEmpty {
                    Text(state.browser.activeTab.adAcceleratorStatus)
                        .font(.caption2)
                        .foregroundStyle(state.browser.activeTab.detectedVideoAd ? .orange : .secondary)
                        .lineLimit(2)
                }
            }

            if !host.isEmpty {
                Divider()
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(host)
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                        Text(hostAllowlisted ? "Protection paused for this site" : "Protected on this site")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(hostAllowlisted ? "Re-enable" : "Pause") {
                        state.browser.toggleAllowlist(for: host)
                    }
                    .controlSize(.small)
                }
            }

            Divider()

            HStack {
                Text("Popups & Threats Stopped")
                    .font(.caption.weight(.semibold))
                Spacer()
                Text("\(state.browser.blockedEvents.count)")
                    .font(.caption.monospacedDigit().weight(.bold))
                    .foregroundStyle(state.browser.blockedEvents.isEmpty ? Color.secondary : Color.green)
                if !state.browser.blockedEvents.isEmpty {
                    Button("Clear") {
                        state.browser.clearBlockedLog()
                    }
                    .buttonStyle(.link)
                    .font(.caption2)
                }
            }

            if state.browser.blockedEvents.isEmpty {
                Text("No popups, unsafe schemes, or harmful redirects intercepted yet this session.")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(state.browser.blockedEvents.prefix(12)) { event in
                            HStack(alignment: .top, spacing: 6) {
                                Image(systemName: event.kind == .popup ? "rectangle.badge.xmark" : "exclamationmark.shield.fill")
                                    .font(.caption2)
                                    .foregroundStyle(.orange)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text("\(event.kind.rawValue) · \(event.host)")
                                        .font(.caption2.weight(.semibold))
                                        .lineLimit(1)
                                    Text(event.detail)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            }
                        }
                    }
                }
                .frame(maxHeight: 150)
            }
        }
        .padding(14)
        .frame(width: 325)
    }
}
