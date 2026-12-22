import AppKit
import Foundation
import Observation
import WebKit

private final class GuardMessageProxy: NSObject, WKScriptMessageHandler {
    private let handler: @MainActor (Any) -> Void

    init(handler: @escaping @MainActor (Any) -> Void) {
        self.handler = handler
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        let body = message.body
        Task { @MainActor in
            self.handler(body)
        }
    }
}

@MainActor
@Observable
public final class BrowserTab: NSObject, Identifiable {
    public let id: UUID
    public let webView: WKWebView

    public var currentURLString: String = ""
    public var addressBarText: String = ""
    public var pageTitle: String = "New Tab"
    public var isLoading: Bool = false
    public var estimatedProgress: Double = 0
    public var canGoBack: Bool = false
    public var canGoForward: Bool = false
    public var pageZoom: CGFloat = 1.0
    public var lastNavigationError: String?
    public var isNewTabPage: Bool = true

    @ObservationIgnored
    weak var controller: BrowserController?
    @ObservationIgnored
    private var observations: [NSKeyValueObservation] = []
    @ObservationIgnored
    private var attachedRuleListId: String?
    @ObservationIgnored
    private var attachedGuardScript: WKUserScript?
    @ObservationIgnored
    private var lastGestureTime: Date = .distantPast

    private static let safariUserAgentSuffix: String = {
        let plistURL = URL(fileURLWithPath: "/Applications/Safari.app/Contents/Info.plist")
        if let dict = NSDictionary(contentsOf: plistURL),
           let version = dict["CFBundleShortVersionString"] as? String,
           !version.isEmpty {
            return "Version/\(version) Safari/605.1.15"
        }
        return "Version/18.0 Safari/605.1.15"
    }()

    public init(id: UUID = UUID(), controller: BrowserController, initialRuleList: WKContentRuleList?, blockerActive: Bool) {
        self.id = id
        self.controller = controller

        let config = WKWebViewConfiguration()
        // CRITICAL: default persistent store preserves logged-in sessions under com.local.EngageStudio.
        config.websiteDataStore = .default()
        config.preferences.javaScriptCanOpenWindowsAutomatically = false
        config.preferences.isElementFullscreenEnabled = true
        config.preferences.isFraudulentWebsiteWarningEnabled = true
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        config.allowsAirPlayForMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.applicationNameForUserAgent = Self.safariUserAgentSuffix

        let view = WKWebView(frame: .zero, configuration: config)
        view.allowsBackForwardNavigationGestures = true
        if #available(macOS 13.3, *) {
            view.isInspectable = true
        }
        self.webView = view
        super.init()

        let proxy = GuardMessageProxy { [weak self] body in
            guard let self, let controller = self.controller else { return }
            guard let dict = body as? [String: Any] else { return }
            let rawURL = (dict["url"] as? String) ?? ""
            let detail = (dict["detail"] as? String) ?? "Blocked popup"
            let host = URL(string: rawURL)?.host ?? self.currentHost
            controller.recordBlockedEvent(kind: .popup, host: host.isEmpty ? "popup" : host, detail: detail)
        }
        config.userContentController.add(proxy, name: "engageGuard")

        view.navigationDelegate = self
        view.uiDelegate = self
        setupObservers()
        applyProtection(ruleList: initialRuleList, enabled: blockerActive)
    }

    public var currentHost: String {
        guard let url = URL(string: currentURLString) else { return "" }
        return ThreatGuard.normalizedHost(from: url)
    }

    public var displayTitle: String {
        if isNewTabPage { return "New Tab" }
        let trimmed = pageTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        if !currentHost.isEmpty { return currentHost }
        return "Loading..."
    }

    public func applyProtection(ruleList: WKContentRuleList?, enabled: Bool) {
        let ucc = webView.configuration.userContentController
        let isHostAllowed = !currentHost.isEmpty && (controller?.isHostAllowlisted(currentHost) ?? false)
        let shouldProtect = enabled && !isHostAllowed

        if shouldProtect, let ruleList {
            if attachedRuleListId != ContentBlocker.identifier {
                ucc.add(ruleList)
                attachedRuleListId = ContentBlocker.identifier
            }
            if attachedGuardScript == nil {
                let script = WKUserScript(
                    source: ContentBlocker.popupGuardScript,
                    injectionTime: .atDocumentStart,
                    forMainFrameOnly: false
                )
                ucc.addUserScript(script)
                attachedGuardScript = script
            }
        } else {
            if let ruleList, attachedRuleListId != nil {
                ucc.remove(ruleList)
                attachedRuleListId = nil
            }
            if attachedGuardScript != nil {
                // Rebuild user scripts without removing message handlers.
                ucc.removeAllUserScripts()
                attachedGuardScript = nil
            }
        }
    }

    public func load(url: URL) {
        if let scheme = url.scheme, ThreatGuard.isUnsafeScheme(scheme) {
            controller?.recordBlockedEvent(kind: .scheme, host: scheme, detail: "Blocked unsafe URL scheme: \(scheme)://")
            lastNavigationError = "Blocked unsafe URL scheme (\(scheme))."
            return
        }
        isNewTabPage = false
        lastNavigationError = nil
        addressBarText = url.absoluteString
        currentURLString = url.absoluteString
        // Re-sync protection against the target host before loading.
        if let controller {
            let host = ThreatGuard.normalizedHost(from: url)
            let allowed = !host.isEmpty && controller.isHostAllowlisted(host)
            applyProtection(ruleList: controller.activeRuleList, enabled: controller.contentBlockerActive && !allowed)
        }
        webView.load(URLRequest(url: url))
    }

    public func resetToNewTab() {
        stopMediaAndCleanup()
        webView.loadHTMLString("", baseURL: nil)
        isNewTabPage = true
        currentURLString = ""
        addressBarText = ""
        pageTitle = "New Tab"
        lastNavigationError = nil
        isLoading = false
        estimatedProgress = 0
    }

    public func stopMediaAndCleanup() {
        webView.stopLoading()
        webView.pauseAllMediaPlayback(completionHandler: nil)
        webView.closeAllMediaPresentations(completionHandler: nil)
    }

    public func teardown() {
        observations.removeAll()
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "engageGuard")
        stopMediaAndCleanup()
        webView.navigationDelegate = nil
        webView.uiDelegate = nil
    }

    public func zoomIn() {
        let next = min(3.0, (pageZoom + 0.1).rounded(toPlaces: 1))
        pageZoom = next
        webView.pageZoom = next
    }

    public func zoomOut() {
        let next = max(0.5, (pageZoom - 0.1).rounded(toPlaces: 1))
        pageZoom = next
        webView.pageZoom = next
    }

    public func resetZoom() {
        pageZoom = 1.0
        webView.pageZoom = 1.0
    }

    private func setupObservers() {
        observations = [
            webView.observe(\.url, options: [.new]) { [weak self] _, _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    guard let url = self.webView.url else { return }
                    let abs = url.absoluteString
                    if abs == "about:blank" && self.isNewTabPage { return }
                    self.isNewTabPage = false
                    self.currentURLString = abs
                    self.addressBarText = abs
                    self.controller?.tabDidUpdateURL(self, url: url)
                }
            },
            webView.observe(\.title, options: [.new]) { [weak self] _, _ in
                Task { @MainActor [weak self] in
                    guard let self, !self.isNewTabPage else { return }
                    let title = self.webView.title ?? ""
                    self.pageTitle = title.isEmpty ? (self.currentHost.isEmpty ? "Untitled" : self.currentHost) : title
                    self.controller?.tabDidUpdateTitle(self)
                }
            },
            webView.observe(\.isLoading, options: [.new]) { [weak self] _, _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.isLoading = self.webView.isLoading
                }
            },
            webView.observe(\.estimatedProgress, options: [.new]) { [weak self] _, _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.estimatedProgress = self.webView.estimatedProgress
                }
            },
            webView.observe(\.canGoBack, options: [.new]) { [weak self] _, _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.canGoBack = self.webView.canGoBack
                }
            },
            webView.observe(\.canGoForward, options: [.new]) { [weak self] _, _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.canGoForward = self.webView.canGoForward
                }
            }
        ]
    }
}

private extension CGFloat {
    func rounded(toPlaces places: Int) -> CGFloat {
        let divisor = pow(10.0, CGFloat(places))
        return (self * divisor).rounded() / divisor
    }
}

extension BrowserTab: WKNavigationDelegate {
    public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard !isNewTabPage else { return }
        lastNavigationError = nil
        if let url = webView.url, url.absoluteString != "about:blank" {
            currentURLString = url.absoluteString
            addressBarText = url.absoluteString
            controller?.tabDidFinishLoading(self, url: url)
        }
    }

    public func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        let nsError = error as NSError
        if nsError.code == NSURLErrorCancelled || nsError.code == 102 { return }
        lastNavigationError = error.localizedDescription
    }

    public func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        let nsError = error as NSError
        if nsError.code == NSURLErrorCancelled || nsError.code == 102 { return }
        lastNavigationError = error.localizedDescription
    }

    public func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void
    ) {
        guard let url = navigationAction.request.url else {
            decisionHandler(.allow)
            return
        }

        if navigationAction.navigationType == .linkActivated {
            lastGestureTime = Date()
        }

        if let scheme = url.scheme?.lowercased() {
            if ThreatGuard.externalHandoffSchemes.contains(scheme) {
                NSWorkspace.shared.open(url)
                decisionHandler(.cancel)
                return
            }
            if ThreatGuard.isUnsafeScheme(scheme) {
                controller?.recordBlockedEvent(kind: .scheme, host: scheme, detail: "Blocked unsafe scheme: \(url.absoluteString.prefix(80))")
                decisionHandler(.cancel)
                return
            }
        }

        // Check harmful/popunder/ad-redirect blocklist for main frame navigations when protection is active.
        if let controller, controller.contentBlockerActive,
           let targetFrame = navigationAction.targetFrame, targetFrame.isMainFrame {
            let currentPageAllowlisted = !currentHost.isEmpty && controller.isHostAllowlisted(currentHost)
            if !currentPageAllowlisted, let matched = ThreatGuard.blockedDomainMatch(for: url) {
                let targetAllowlisted = controller.isHostAllowlisted(matched)
                if !targetAllowlisted {
                    controller.recordBlockedEvent(
                        kind: .threat,
                        host: matched,
                        detail: "Blocked navigation to \(url.host ?? matched)"
                    )
                    lastNavigationError = "Blocked harmful or ad-redirect domain: \(matched)"
                    decisionHandler(.cancel)
                    return
                }
            }
        }

        // Command-clicking a link opens it in a new tab like Safari/Chrome.
        if navigationAction.navigationType == .linkActivated,
           navigationAction.modifierFlags.contains(.command),
           let controller {
            controller.openInNewTab(url: url, switchToTab: false)
            decisionHandler(.cancel)
            return
        }

        decisionHandler(.allow)
    }

    public func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationResponse: WKNavigationResponse,
        decisionHandler: @escaping @MainActor (WKNavigationResponsePolicy) -> Void
    ) {
        if !navigationResponse.canShowMIMEType {
            decisionHandler(.download)
            return
        }
        decisionHandler(.allow)
    }

    public func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        if let controller {
            download.delegate = controller
        }
    }

    public func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        if let controller {
            download.delegate = controller
        }
    }
}

extension BrowserTab: WKUIDelegate {
    public func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        guard let url = navigationAction.request.url else { return nil }
        guard let controller else { return nil }

        // Block unsafe schemes immediately.
        if let scheme = url.scheme, ThreatGuard.isUnsafeScheme(scheme) {
            controller.recordBlockedEvent(kind: .scheme, host: scheme, detail: "Blocked popup scheme: \(scheme)://")
            return nil
        }

        // Block known ad/popunder/malvertising popup domains when blocker is active.
        let currentAllowed = !currentHost.isEmpty && controller.isHostAllowlisted(currentHost)
        if controller.contentBlockerActive && !currentAllowed {
            if let matched = ThreatGuard.blockedDomainMatch(for: url) {
                controller.recordBlockedEvent(kind: .threat, host: matched, detail: "Blocked popup to \(matched)")
                return nil
            }
            // If triggered programmatically without a recent user link activation, treat as popup ad.
            let timeSinceGesture = Date().timeIntervalSince(lastGestureTime)
            if navigationAction.navigationType == .other && timeSinceGesture > 1.5 {
                let host = ThreatGuard.normalizedHost(from: url)
                // Allow same-domain or OAuth popups in-tab seamlessly.
                let isSameDomain = !currentHost.isEmpty && (host == currentHost || host.hasSuffix("." + currentHost))
                if !isSameDomain && !controller.isHostAllowlisted(host) {
                    controller.recordBlockedEvent(kind: .popup, host: host.isEmpty ? "popup" : host, detail: "Blocked script popup: \(host)")
                    return nil
                }
            }
        }

        // Legitimate target="_blank" or OAuth popup opens in a clean new tab.
        controller.openInNewTab(url: url, switchToTab: true)
        return nil
    }

    public func webView(
        _ webView: WKWebView,
        runJavaScriptAlertPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping @MainActor () -> Void
    ) {
        let alert = NSAlert()
        alert.messageText = currentHost.isEmpty ? "Page Alert" : currentHost
        alert.informativeText = message
        alert.addButton(withTitle: "OK")
        alert.runModal()
        completionHandler()
    }

    public func webView(
        _ webView: WKWebView,
        runJavaScriptConfirmPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping @MainActor (Bool) -> Void
    ) {
        let alert = NSAlert()
        alert.messageText = currentHost.isEmpty ? "Confirm" : currentHost
        alert.informativeText = message
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Cancel")
        let response = alert.runModal()
        completionHandler(response == .alertFirstButtonReturn)
    }

    public func webView(
        _ webView: WKWebView,
        runJavaScriptTextInputPanelWithPrompt prompt: String,
        defaultText: String?,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping @MainActor (String?) -> Void
    ) {
        let alert = NSAlert()
        alert.messageText = currentHost.isEmpty ? "Input" : currentHost
        alert.informativeText = prompt
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
        field.stringValue = defaultText ?? ""
        alert.accessoryView = field
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Cancel")
        let response = alert.runModal()
        completionHandler(response == .alertFirstButtonReturn ? field.stringValue : nil)
    }
}

@MainActor
@Observable
public final class BrowserController: NSObject {
    private static let blockerEnabledKey = "engageStudio.adBlockerEnabled"
    private static let allowlistKey = "engageStudio.adBlockerAllowlist"
    private static let warnDownloadsKey = "engageStudio.warnRiskyDownloads"

    public var tabs: [BrowserTab] = []
    public var activeTabId: UUID
    public var closedTabURLs: [String] = []

    public var contentBlockerActive: Bool
    public var warnRiskyDownloads: Bool
    public var allowlistedHosts: Set<String>
    public var blockedEvents: [BlockedEvent] = []
    public var showFindBar: Bool = false
    public var findQuery: String = ""
    public var focusAddressBarToken: Int = 0
    public var activeDownloadMessage: String?

    @ObservationIgnored
    var activeRuleList: WKContentRuleList?
    @ObservationIgnored
    public var onURLChanged: ((URL) -> Void)?
    @ObservationIgnored
    public var onPageFinished: ((URL) -> Void)?
    @ObservationIgnored
    public var onStatusToast: ((String, Bool) -> Void)?

    public override init() {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: Self.blockerEnabledKey) == nil {
            self.contentBlockerActive = true
        } else {
            self.contentBlockerActive = defaults.bool(forKey: Self.blockerEnabledKey)
        }
        if defaults.object(forKey: Self.warnDownloadsKey) == nil {
            self.warnRiskyDownloads = true
        } else {
            self.warnRiskyDownloads = defaults.bool(forKey: Self.warnDownloadsKey)
        }
        let savedList = defaults.stringArray(forKey: Self.allowlistKey) ?? []
        self.allowlistedHosts = Set(savedList.map { $0.lowercased() })
        self.activeTabId = UUID()
        super.init()

        let firstTab = BrowserTab(id: activeTabId, controller: self, initialRuleList: nil, blockerActive: contentBlockerActive)
        self.tabs = [firstTab]
        installContentBlocker()
    }

    public var activeTab: BrowserTab {
        if let hit = tabs.first(where: { $0.id == activeTabId }) {
            return hit
        }
        if let first = tabs.first {
            return first
        }
        let fallback = BrowserTab(controller: self, initialRuleList: activeRuleList, blockerActive: contentBlockerActive)
        tabs = [fallback]
        activeTabId = fallback.id
        return fallback
    }

    // Convenience passthroughs keeping AppState & ComposeView concise.
    public var webView: WKWebView { activeTab.webView }
    public var currentURLString: String { activeTab.currentURLString }
    public var currentHost: String { activeTab.currentHost }
    public var pageTitle: String { activeTab.pageTitle }
    public var isLoading: Bool { activeTab.isLoading }
    public var estimatedProgress: Double { activeTab.estimatedProgress }
    public var canGoBack: Bool { activeTab.canGoBack }
    public var canGoForward: Bool { activeTab.canGoForward }
    public var lastNavigationError: String? {
        get { activeTab.lastNavigationError }
        set { activeTab.lastNavigationError = newValue }
    }
    public var addressBarText: String {
        get { activeTab.addressBarText }
        set { activeTab.addressBarText = newValue }
    }

    // MARK: - Tabs

    @discardableResult
    public func createNewTab(urlString: String? = nil, switchToTab: Bool = true) -> BrowserTab {
        let tab = BrowserTab(controller: self, initialRuleList: activeRuleList, blockerActive: contentBlockerActive)
        tabs.append(tab)
        if switchToTab {
            activeTabId = tab.id
        }
        if let urlString, !urlString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            load(urlString: urlString, in: tab)
        } else if switchToTab {
            focusAddressBarToken += 1
        }
        return tab
    }

    public func openInNewTab(url: URL, switchToTab: Bool = true) {
        let tab = BrowserTab(controller: self, initialRuleList: activeRuleList, blockerActive: contentBlockerActive)
        tabs.append(tab)
        if switchToTab {
            activeTabId = tab.id
        }
        tab.load(url: url)
    }

    public func selectTab(_ id: UUID) {
        guard tabs.contains(where: { $0.id == id }) else { return }
        activeTabId = id
        if let url = activeTab.webView.url, !activeTab.isNewTabPage {
            onURLChanged?(url)
        }
    }

    public func selectNextTab() {
        guard tabs.count > 1, let idx = tabs.firstIndex(where: { $0.id == activeTabId }) else { return }
        let next = (idx + 1) % tabs.count
        selectTab(tabs[next].id)
    }

    public func selectPreviousTab() {
        guard tabs.count > 1, let idx = tabs.firstIndex(where: { $0.id == activeTabId }) else { return }
        let prev = (idx - 1 + tabs.count) % tabs.count
        selectTab(tabs[prev].id)
    }

    public func selectTab(at index: Int) {
        guard tabs.indices.contains(index) else { return }
        selectTab(tabs[index].id)
    }

    public func duplicateTab(_ id: UUID) {
        guard let source = tabs.first(where: { $0.id == id }) else { return }
        if source.isNewTabPage || source.currentURLString.isEmpty {
            createNewTab(switchToTab: true)
        } else {
            createNewTab(urlString: source.currentURLString, switchToTab: true)
        }
    }

    public func closeTab(_ id: UUID) {
        guard let idx = tabs.firstIndex(where: { $0.id == id }) else { return }
        let tab = tabs[idx]
        if !tab.currentURLString.isEmpty && !tab.isNewTabPage {
            closedTabURLs.append(tab.currentURLString)
            if closedTabURLs.count > 20 {
                closedTabURLs.removeFirst()
            }
        }
        if tabs.count == 1 {
            // Keep window open with a fresh New Tab rather than killing the app.
            tab.resetToNewTab()
            focusAddressBarToken += 1
            return
        }
        tab.teardown()
        tabs.remove(at: idx)
        if activeTabId == id {
            let nextIndex = min(idx, tabs.count - 1)
            activeTabId = tabs[nextIndex].id
            if let url = activeTab.webView.url, !activeTab.isNewTabPage {
                onURLChanged?(url)
            }
        }
    }

    public func closeOtherTabs(keeping id: UUID) {
        guard tabs.contains(where: { $0.id == id }) else { return }
        for tab in tabs where tab.id != id {
            if !tab.currentURLString.isEmpty && !tab.isNewTabPage {
                closedTabURLs.append(tab.currentURLString)
            }
            tab.teardown()
        }
        tabs.removeAll(where: { $0.id != id })
        activeTabId = id
    }

    public func reopenClosedTab() {
        guard let last = closedTabURLs.popLast() else { return }
        createNewTab(urlString: last, switchToTab: true)
    }

    // MARK: - Navigation

    public func load(urlString: String, in targetTab: BrowserTab? = nil) {
        let tab = targetTab ?? activeTab
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let targetURL: URL?
        if trimmed.contains("://"), let direct = URL(string: trimmed) {
            targetURL = direct
        } else if !trimmed.contains(" ") && trimmed.contains(".") {
            targetURL = URL(string: "https://\(trimmed)")
        } else {
            let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? trimmed
            targetURL = URL(string: "https://www.google.com/search?q=\(encoded)")
        }

        guard let url = targetURL else { return }
        tab.load(url: url)
    }

    public func goBack() {
        if activeTab.webView.canGoBack {
            activeTab.webView.goBack()
        }
    }

    public func goForward() {
        if activeTab.webView.canGoForward {
            activeTab.webView.goForward()
        }
    }

    public func reload() {
        guard !activeTab.isNewTabPage else { return }
        activeTab.lastNavigationError = nil
        activeTab.webView.reload()
    }

    public func stopLoading() {
        activeTab.webView.stopLoading()
    }

    public func reloadTab(_ id: UUID) {
        guard let tab = tabs.first(where: { $0.id == id }), !tab.isNewTabPage else { return }
        tab.webView.reload()
    }

    // MARK: - Find in Page & Zoom

    public func triggerFindBar() {
        showFindBar = true
    }

    public func findNext() {
        let query = findQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }
        let config = WKFindConfiguration()
        config.backwards = false
        config.wraps = true
        activeTab.webView.find(query, configuration: config) { _ in }
    }

    public func findPrevious() {
        let query = findQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }
        let config = WKFindConfiguration()
        config.backwards = true
        config.wraps = true
        activeTab.webView.find(query, configuration: config) { _ in }
    }

    public func zoomIn() { activeTab.zoomIn() }
    public func zoomOut() { activeTab.zoomOut() }
    public func resetZoom() { activeTab.resetZoom() }

    // MARK: - Content Blocker & Threat Guard

    private func installContentBlocker() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            if let ruleList = await ContentBlocker.loadRuleList() {
                self.activeRuleList = ruleList
                for tab in self.tabs {
                    tab.applyProtection(ruleList: ruleList, enabled: self.contentBlockerActive)
                }
            }
        }
    }

    public func setContentBlockerEnabled(_ enabled: Bool) {
        contentBlockerActive = enabled
        UserDefaults.standard.set(enabled, forKey: Self.blockerEnabledKey)
        for tab in tabs {
            tab.applyProtection(ruleList: activeRuleList, enabled: enabled)
        }
        if !activeTab.isNewTabPage {
            activeTab.webView.reload()
        }
    }

    public func toggleContentBlocker() {
        setContentBlockerEnabled(!contentBlockerActive)
    }

    public func setWarnRiskyDownloads(_ warn: Bool) {
        warnRiskyDownloads = warn
        UserDefaults.standard.set(warn, forKey: Self.warnDownloadsKey)
    }

    public func isHostAllowlisted(_ host: String) -> Bool {
        ThreatGuard.isHostAllowlisted(host, allowlist: allowlistedHosts)
    }

    public func toggleAllowlist(for host: String) {
        let cleaned = host.lowercased().hasPrefix("www.") ? String(host.lowercased().dropFirst(4)) : host.lowercased()
        guard !cleaned.isEmpty else { return }
        if allowlistedHosts.contains(cleaned) {
            allowlistedHosts.remove(cleaned)
        } else {
            allowlistedHosts.insert(cleaned)
        }
        UserDefaults.standard.set(Array(allowlistedHosts).sorted(), forKey: Self.allowlistKey)
        for tab in tabs {
            tab.applyProtection(ruleList: activeRuleList, enabled: contentBlockerActive)
        }
        if !activeTab.isNewTabPage && activeTab.currentHost == cleaned {
            activeTab.webView.reload()
        }
    }

    public func clearBlockedLog() {
        blockedEvents.removeAll()
    }

    func recordBlockedEvent(kind: BlockedEventKind, host: String, detail: String) {
        let event = BlockedEvent(kind: kind, host: host, detail: detail)
        blockedEvents.insert(event, at: 0)
        if blockedEvents.count > 60 {
            blockedEvents.removeLast()
        }
    }

    // MARK: - Internal Tab Callbacks

    func tabDidUpdateURL(_ tab: BrowserTab, url: URL) {
        if tab.id == activeTabId {
            onURLChanged?(url)
        }
    }

    func tabDidUpdateTitle(_ tab: BrowserTab) {
        // Observed directly via @Observable on BrowserTab.
    }

    func tabDidFinishLoading(_ tab: BrowserTab, url: URL) {
        if tab.id == activeTabId {
            onPageFinished?(url)
        }
    }

    // MARK: - Engage Studio JS Helpers

    public func extractContext(for platform: Platform) async -> PageContext {
        guard !activeTab.isNewTabPage else { return .empty }
        let script = PageScripts.extractionScript(for: platform)
        do {
            let raw = try await activeTab.webView.evaluateJavaScript(script)
            guard let jsonString = raw as? String,
                  let data = jsonString.data(using: .utf8) else {
                return PageContext(url: currentURLString, pageTitle: pageTitle, title: pageTitle)
            }
            var decoded = try JSONDecoder().decode(PageContext.self, from: data)
            decoded.extractedAt = Date()
            return decoded
        } catch {
            return PageContext(url: currentURLString, pageTitle: pageTitle, title: pageTitle)
        }
    }

    public func captureSelectedText() async -> String {
        guard !activeTab.isNewTabPage else { return "" }
        do {
            let raw = try await activeTab.webView.evaluateJavaScript(PageScripts.selectedTextScript)
            return (raw as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        } catch {
            return ""
        }
    }

    public func insertReply(_ text: String, platform: Platform) async -> InsertOutcome {
        guard !activeTab.isNewTabPage else {
            Self.copyToClipboard(text)
            return .copiedFallback(reason: "New Tab open — copied draft to clipboard.")
        }
        let script = PageScripts.insertTextScript(text: text, platform: platform)
        do {
            let raw = try await activeTab.webView.evaluateJavaScript(script)
            if let jsonString = raw as? String,
               let data = jsonString.data(using: .utf8),
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let status = obj["status"] as? String {
                if status == "inserted" {
                    let selector = (obj["selector"] as? String) ?? "reply box"
                    return .inserted(selector: selector)
                }
            }
            Self.copyToClipboard(text)
            return .copiedFallback(reason: "No active reply box found — copied draft to clipboard.")
        } catch {
            Self.copyToClipboard(text)
            return .copiedFallback(reason: "Page injection failed — copied draft to clipboard.")
        }
    }

    public static func copyToClipboard(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }
}

extension BrowserController: WKDownloadDelegate {
    public func download(
        _ download: WKDownload,
        decideDestinationUsing response: URLResponse,
        suggestedFilename: String,
        completionHandler: @escaping @MainActor (URL?) -> Void
    ) {
        let safeName = suggestedFilename.isEmpty ? "download" : suggestedFilename
        if warnRiskyDownloads && ThreatGuard.isRiskyDownload(filename: safeName) {
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = "Potentially Risky Download"
            alert.informativeText = "“\(safeName)” is an executable or installer file from \(response.url?.host ?? "an unknown site"). Only download it if you trust the source."
            alert.addButton(withTitle: "Block Download")
            alert.addButton(withTitle: "Download Anyway")
            if alert.runModal() == .alertFirstButtonReturn {
                recordBlockedEvent(kind: .download, host: response.url?.host ?? "download", detail: "Blocked \(safeName)")
                onStatusToast?("Blocked risky download: \(safeName)", false)
                completionHandler(nil)
                return
            }
        }

        let downloadsDir = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first!
        var destination = downloadsDir.appendingPathComponent(safeName)
        let ext = destination.pathExtension
        let stem = destination.deletingPathExtension().lastPathComponent
        var counter = 1
        while FileManager.default.fileExists(atPath: destination.path) {
            let candidate = ext.isEmpty ? "\(stem) (\(counter))" : "\(stem) (\(counter)).\(ext)"
            destination = downloadsDir.appendingPathComponent(candidate)
            counter += 1
        }
        activeDownloadMessage = "Downloading \(destination.lastPathComponent)..."
        completionHandler(destination)
    }

    public func downloadDidFinish(_ download: WKDownload) {
        activeDownloadMessage = nil
        onStatusToast?("Download finished — saved to ~/Downloads", false)
    }

    public func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        activeDownloadMessage = nil
        onStatusToast?("Download failed: \(error.localizedDescription)", true)
    }
}
