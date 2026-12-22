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
    @FocusState private var isAddressBarFocused: Bool
    @FocusState private var isFindFieldFocused: Bool
    @State private var showShieldPopover = false
    @State private var newTabQuery = ""

    var body: some View {
        VStack(spacing: 0) {
            tabStrip
            Divider()
            platformStrip
            Divider()
            navigationBar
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
        .onChange(of: state.browser.focusAddressBarToken) { _, _ in
            isAddressBarFocused = true
        }
        .onChange(of: state.browser.showFindBar) { _, isVisible in
            if isVisible {
                isFindFieldFocused = true
            }
        }
    }

    // MARK: - Tab Strip

    private var tabStrip: some View {
        HStack(spacing: 4) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(state.browser.tabs) { tab in
                        tabChip(tab)
                    }
                }
                .padding(.vertical, 4)
            }

            Button {
                state.browser.createNewTab(switchToTab: true)
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 12, weight: .semibold))
                    .frame(width: 26, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .help("New Tab (⌘T)")
        }
        .padding(.horizontal, 8)
        .frame(height: 34)
        .background(Color(nsColor: .underPageBackgroundColor).opacity(0.7))
    }

    private func tabChip(_ tab: BrowserTab) -> some View {
        let isActive = tab.id == state.browser.activeTabId
        return HStack(spacing: 6) {
            if tab.isLoading {
                ProgressView()
                    .controlSize(.mini)
                    .frame(width: 12, height: 12)
            } else {
                Image(systemName: iconForTab(tab))
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(isActive ? Color.accentColor : Color.secondary)
                    .frame(width: 12, height: 12)
            }

            Text(tab.displayTitle)
                .font(.system(size: 11.5, weight: isActive ? .semibold : .regular))
                .foregroundStyle(isActive ? .primary : .secondary)
                .lineLimit(1)
                .frame(minWidth: 50, maxWidth: 170, alignment: .leading)

            Button {
                state.browser.closeTab(tab.id)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 15, height: 15)
                    .background(Circle().fill(Color.primary.opacity(isActive ? 0.08 : 0.04)))
            }
            .buttonStyle(.plain)
            .help("Close Tab (⌘W)")
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(isActive ? Color(nsColor: .windowBackgroundColor) : Color.primary.opacity(0.03))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .stroke(isActive ? Color.primary.opacity(0.14) : Color.primary.opacity(0.05), lineWidth: 0.75)
        )
        .shadow(color: isActive ? .black.opacity(0.06) : .clear, radius: 2, y: 1)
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

    // MARK: - Platform Quick Bar

    private var platformStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(state.enabledPlatforms) { platform in
                    let isSelected = !state.browser.activeTab.isNewTabPage && state.selectedPlatformId == platform.id
                    let accent = Color(hex: platform.accentHex)
                    Button {
                        if NSEvent.modifierFlags.contains(.command) {
                            state.openPlatformInNewTab(platform)
                        } else {
                            state.selectPlatform(platform)
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: platform.symbolName)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(isSelected ? .white : accent)
                            Text(platform.name)
                                .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                                .foregroundStyle(isSelected ? .white : .primary)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(
                            Capsule()
                                .fill(isSelected ? accent : Color.primary.opacity(0.05))
                        )
                        .overlay(
                            Capsule()
                                .stroke(isSelected ? accent.opacity(0.8) : Color.primary.opacity(0.08), lineWidth: 0.75)
                        )
                    }
                    .buttonStyle(.plain)
                    .help("Open \(platform.name) (⌘-click for new tab)")
                    .contextMenu {
                        Button("Open in Current Tab") { state.selectPlatform(platform) }
                        Button("Open in New Tab") { state.openPlatformInNewTab(platform) }
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    // MARK: - Navigation Bar

    private var navigationBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 2) {
                Button {
                    state.browser.goBack()
                } label: {
                    Image(systemName: "chevron.left")
                        .frame(width: 24, height: 24)
                }
                .disabled(!state.browser.canGoBack)
                .help("Back (⌘[)")

                Button {
                    state.browser.goForward()
                } label: {
                    Image(systemName: "chevron.right")
                        .frame(width: 24, height: 24)
                }
                .disabled(!state.browser.canGoForward)
                .help("Forward (⌘])")

                Button {
                    if state.browser.isLoading {
                        state.browser.stopLoading()
                    } else {
                        state.browser.reload()
                    }
                } label: {
                    Image(systemName: state.browser.isLoading ? "xmark" : "arrow.clockwise")
                        .frame(width: 24, height: 24)
                }
                .disabled(state.browser.activeTab.isNewTabPage)
                .help(state.browser.isLoading ? "Stop" : "Reload (⌘R)")
            }
            .buttonStyle(.borderless)

            HStack(spacing: 6) {
                Image(systemName: state.browser.currentURLString.hasPrefix("https://") ? "lock.fill" : "magnifyingglass")
                    .font(.system(size: 11))
                    .foregroundStyle(state.browser.currentURLString.hasPrefix("https://") ? .green : .secondary)

                TextField(
                    "Enter URL or search the web...",
                    text: Binding(
                        get: { state.browser.addressBarText },
                        set: { state.browser.addressBarText = $0 }
                    )
                )
                .textFieldStyle(.plain)
                .font(.system(size: 12.5))
                .focused($isAddressBarFocused)
                .onSubmit {
                    state.browser.load(urlString: state.browser.addressBarText)
                    isAddressBarFocused = false
                }

                if !state.browser.addressBarText.isEmpty && isAddressBarFocused {
                    Button {
                        state.browser.addressBarText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }

                if abs(state.browser.activeTab.pageZoom - 1.0) > 0.01 {
                    Button {
                        state.browser.resetZoom()
                    } label: {
                        Text("\(Int((state.browser.activeTab.pageZoom * 100).rounded()))%")
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Color.primary.opacity(0.08), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .help("Reset zoom (⌘0)")
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(isAddressBarFocused ? Color.accentColor.opacity(0.6) : Color.primary.opacity(0.10), lineWidth: 1)
            )

            // Built-in Ad, Popup & Threat Shield
            Button {
                showShieldPopover.toggle()
            } label: {
                HStack(spacing: 3) {
                    let hostAllowed = !state.browser.currentHost.isEmpty && state.browser.isHostAllowlisted(state.browser.currentHost)
                    let shieldOn = state.browser.contentBlockerActive && !hostAllowed
                    Image(systemName: shieldOn ? "shield.checkered" : "shield.slash")
                        .foregroundStyle(shieldOn ? .green : (hostAllowed ? .orange : .secondary))
                    if !state.browser.blockedEvents.isEmpty {
                        Text("\(state.browser.blockedEvents.count)")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.green)
                    }
                }
                .padding(.horizontal, 6)
                .frame(height: 24)
            }
            .buttonStyle(.borderless)
            .help("Built-in Ad, Popup & Threat Blocker")
            .popover(isPresented: $showShieldPopover, arrowEdge: .bottom) {
                shieldPopoverView
            }

            Button {
                Task { await state.extractActivePageContext() }
            } label: {
                HStack(spacing: 4) {
                    if state.isExtractingContext {
                        ProgressView()
                            .controlSize(.mini)
                    } else {
                        Image(systemName: "text.viewfinder")
                    }
                    Text("Extract")
                        .font(.system(size: 12, weight: .medium))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(state.browser.activeTab.isNewTabPage)
            .help("Extract thread/post context from the active page (⌘⇧E)")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var shieldPopoverView: some View {
        let host = state.browser.currentHost
        let hostAllowlisted = !host.isEmpty && state.browser.isHostAllowlisted(host)
        let activeForSite = state.browser.contentBlockerActive && !hostAllowlisted

        return VStack(alignment: .leading, spacing: 10) {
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
        let quickLinks: [(name: String, url: String, symbol: String, hex: String)] = [
            ("YouTube", "https://www.youtube.com", "play.rectangle.fill", "#FF0033"),
            ("Reddit", "https://www.reddit.com", "bubble.left.and.bubble.right.fill", "#FF4500"),
            ("Hacker News", "https://news.ycombinator.com", "chevron.left.forwardslash.chevron.right", "#FF6600"),
            ("X / Twitter", "https://x.com", "at", "#1DA1F2"),
            ("GitHub", "https://github.com", "curlybraces", "#8B949E"),
            ("LinkedIn", "https://www.linkedin.com", "briefcase.fill", "#0A66C2"),
            ("Wikipedia", "https://en.wikipedia.org", "book.fill", "#64748B"),
            ("Google", "https://www.google.com", "magnifyingglass", "#4285F4")
        ]

        return ScrollView {
            VStack(spacing: 28) {
                Spacer(minLength: 48)

                VStack(spacing: 8) {
                    Image(systemName: "safari.fill")
                        .font(.system(size: 38))
                        .foregroundStyle(
                            LinearGradient(
                                colors: [Color(hex: "#FF4500"), Color(hex: "#4F46E5")],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    Text("New Tab")
                        .font(.system(size: 26, weight: .bold))
                    Text("Browse normally, watch fullscreen video, or draft replies with Engage Studio.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("Search Google or enter a website URL...", text: $newTabQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 14))
                        .onSubmit {
                            let target = newTabQuery
                            newTabQuery = ""
                            state.browser.load(urlString: target)
                        }
                    if !newTabQuery.isEmpty {
                        Button("Go") {
                            let target = newTabQuery
                            newTabQuery = ""
                            state.browser.load(urlString: target)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .frame(maxWidth: 520)
                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.12), lineWidth: 1))
                .shadow(color: .black.opacity(0.05), radius: 8, y: 2)

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 112, maximum: 140), spacing: 12)], spacing: 12) {
                    ForEach(quickLinks, id: \.name) { item in
                        Button {
                            state.browser.load(urlString: item.url)
                        } label: {
                            VStack(spacing: 8) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(Color(hex: item.hex).opacity(0.14))
                                        .frame(width: 46, height: 46)
                                    Image(systemName: item.symbol)
                                        .font(.system(size: 18, weight: .semibold))
                                        .foregroundStyle(Color(hex: item.hex))
                                }
                                Text(item.name)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(.primary)
                            }
                            .padding(.vertical, 12)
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
                    }
                }
                .frame(maxWidth: 560)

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

                    Label("⌘T New Tab  ·  ⌘W Close  ·  ⌘⇧I Toggle Studio", systemImage: "keyboard")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 4)

                Spacer(minLength: 40)
            }
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .background(Color(nsColor: .windowBackgroundColor))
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
