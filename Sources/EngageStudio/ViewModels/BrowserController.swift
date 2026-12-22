import AppKit
import Foundation
import Observation
import WebKit

@MainActor
@Observable
public final class BrowserController: NSObject {
    public let webView: WKWebView

    public var currentURLString: String = ""
    public var addressBarText: String = ""
    public var pageTitle: String = ""
    public var isLoading: Bool = false
    public var estimatedProgress: Double = 0
    public var canGoBack: Bool = false
    public var canGoForward: Bool = false
    public var contentBlockerActive: Bool = false
    public var lastNavigationError: String?

    @ObservationIgnored
    public var onURLChanged: ((URL) -> Void)?
    @ObservationIgnored
    public var onPageFinished: ((URL) -> Void)?
    @ObservationIgnored
    private var observations: [NSKeyValueObservation] = []
    @ObservationIgnored
    private var activeRuleList: WKContentRuleList?

    public override init() {
        let config = WKWebViewConfiguration()
        // CRITICAL: default persistent store preserves logged-in sessions under com.local.EngageStudio.
        config.websiteDataStore = .default()
        config.preferences.javaScriptCanOpenWindowsAutomatically = false
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        config.mediaTypesRequiringUserActionForPlayback = [.all]

        let view = WKWebView(frame: .zero, configuration: config)
        view.allowsBackForwardNavigationGestures = true
        if #available(macOS 13.3, *) {
            view.isInspectable = true
        }
        self.webView = view
        super.init()

        view.navigationDelegate = self
        view.uiDelegate = self
        setupObservers()
        installContentBlocker()
    }

    private func setupObservers() {
        observations = [
            webView.observe(\.url, options: [.new]) { [weak self] _, _ in
                Task { @MainActor [weak self] in
                    guard let self, let url = self.webView.url else { return }
                    let abs = url.absoluteString
                    self.currentURLString = abs
                    self.addressBarText = abs
                    self.onURLChanged?(url)
                }
            },
            webView.observe(\.title, options: [.new]) { [weak self] _, _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.pageTitle = self.webView.title ?? ""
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

    private func installContentBlocker() {
        Task { @MainActor [weak self] in
            guard let self else { return }
            if let ruleList = await ContentBlocker.loadRuleList() {
                self.activeRuleList = ruleList
                self.webView.configuration.userContentController.add(ruleList)
                self.contentBlockerActive = true
            }
        }
    }

    public func toggleContentBlocker() {
        let controller = webView.configuration.userContentController
        if contentBlockerActive {
            if let activeRuleList {
                controller.remove(activeRuleList)
            }
            contentBlockerActive = false
        } else if let activeRuleList {
            controller.add(activeRuleList)
            contentBlockerActive = true
        } else {
            installContentBlocker()
        }
    }

    public func load(urlString: String) {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        lastNavigationError = nil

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
        addressBarText = url.absoluteString
        webView.load(URLRequest(url: url))
    }

    public func goBack() {
        if webView.canGoBack { webView.goBack() }
    }

    public func goForward() {
        if webView.canGoForward { webView.goForward() }
    }

    public func reload() {
        lastNavigationError = nil
        webView.reload()
    }

    public func stopLoading() {
        webView.stopLoading()
    }

    public func extractContext(for platform: Platform) async -> PageContext {
        let script = PageScripts.extractionScript(for: platform)
        do {
            let raw = try await webView.evaluateJavaScript(script)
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
        do {
            let raw = try await webView.evaluateJavaScript(PageScripts.selectedTextScript)
            return (raw as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        } catch {
            return ""
        }
    }

    public func insertReply(_ text: String, platform: Platform) async -> InsertOutcome {
        let script = PageScripts.insertTextScript(text: text, platform: platform)
        do {
            let raw = try await webView.evaluateJavaScript(script)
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

extension BrowserController: WKNavigationDelegate {
    public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        lastNavigationError = nil
        if let url = webView.url {
            currentURLString = url.absoluteString
            addressBarText = url.absoluteString
            onPageFinished?(url)
        }
    }

    public func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        let nsError = error as NSError
        if nsError.code == NSURLErrorCancelled { return }
        lastNavigationError = error.localizedDescription
    }

    public func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        let nsError = error as NSError
        if nsError.code == NSURLErrorCancelled { return }
        lastNavigationError = error.localizedDescription
    }

    public func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void
    ) {
        if let url = navigationAction.request.url,
           let scheme = url.scheme?.lowercased(),
           scheme != "http", scheme != "https", scheme != "about", scheme != "blob", scheme != "data" {
            NSWorkspace.shared.open(url)
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }
}

extension BrowserController: WKUIDelegate {
    public func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        // Open target="_blank" and OAuth popups in the current tab so logged-in context stays seamless.
        if navigationAction.targetFrame == nil, let url = navigationAction.request.url {
            webView.load(URLRequest(url: url))
        }
        return nil
    }
}
