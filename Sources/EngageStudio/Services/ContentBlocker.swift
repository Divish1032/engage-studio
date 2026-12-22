import Foundation
import WebKit

public enum BlockedEventKind: String, Sendable {
    case popup = "Popup"
    case threat = "Harmful / Ad Redirect"
    case scheme = "Unsafe Scheme"
    case download = "Blocked Download"
}

public struct BlockedEvent: Identifiable, Equatable, Sendable {
    public let id = UUID()
    public let kind: BlockedEventKind
    public let host: String
    public let detail: String
    public let timestamp: Date

    public init(kind: BlockedEventKind, host: String, detail: String, timestamp: Date = Date()) {
        self.kind = kind
        self.host = host
        self.detail = detail
        self.timestamp = timestamp
    }
}

public struct AdAcceleratorAssets: Sendable {
    public let version: String
    public let bundledRoot: URL
    public let scriptSource: String
    public let cosmeticCount: Int
    public let networkRuleCount: Int
    public let threatDomainSet: Set<String>
    public let ruleListJSON: String?
}

public enum ThreatGuard {
    /// Fallback baseline domains used before Ad Accelerator's 253k+ domain lists finish loading (or in unit tests).
    public static let blockedNavigationDomains: [String] = [
        "popads.net", "popcash.net", "propellerads.com", "adsterra.com",
        "exoclick.com", "juicyads.com", "hilltopads.net", "trafficjunky.net",
        "trafficstars.com", "clickadu.com", "bidvertiser.com", "revenuehits.com",
        "adcash.com", "onclickads.net", "onclickmax.com", "onclickpredictiv.com",
        "highperformanceformat.com", "profitabledisplaynetwork.com", "topcreativeformat.com",
        "effectivegatecpm.com", "ad-maven.com", "admaven.com", "pushub.net",
        "syndication.exdynsrv.com", "syndication.realsrv.com", "magsrv.com",
        "doubleclick.net", "googlesyndication.com", "googleadservices.com",
        "adservice.google.com", "taboola.com", "outbrain.com", "mgid.com",
        "revcontent.com", "zergnet.com", "adnxs.com", "criteo.com",
        "coinhive.com", "coin-hive.com", "crypto-loot.com", "cryptoloot.pro",
        "jsecoin.com", "authedmine.com", "mineralt.io", "webminepool.com",
        "minero.cc", "deepminer.com", "ppoi.org", "monerominer.rocks",
        "adf.ly", "bc.vc", "ouo.io", "sh.st", "shortest.com",
        "linkvertise.com", "adfly.com", "hai8g.com"
    ]

    public static let safeNavigationSchemes: Set<String> = [
        "http", "https", "about", "blob", "data"
    ]

    public static let externalHandoffSchemes: Set<String> = [
        "mailto"
    ]

    public static let riskyDownloadExtensions: Set<String> = [
        "dmg", "pkg", "mpkg", "app", "command", "tool", "sh", "bash", "zsh",
        "exe", "msi", "bat", "cmd", "scr", "vbs", "ps1", "jar", "hta", "iso", "mobileconfig"
    ]

    public static func normalizedHost(from url: URL) -> String {
        guard let host = url.host?.lowercased() else { return "" }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    public static func isHostAllowlisted(_ host: String, allowlist: Set<String>) -> Bool {
        let lower = host.lowercased()
        let stripped = lower.hasPrefix("www.") ? String(lower.dropFirst(4)) : lower
        return allowlist.contains { entry in
            let item = entry.lowercased()
            return stripped == item || stripped.hasSuffix("." + item)
        }
    }

    /// Walks domain labels right-to-left (`sub.a.example.com` -> `a.example.com` -> `example.com`)
    /// so lookups against 250k+ HaGeZi domains run in O(label count) microseconds.
    public static func blockedDomainMatch(for url: URL, in domainSet: Set<String>) -> String? {
        guard let host = url.host?.lowercased(), !host.isEmpty else { return nil }
        var candidate = host
        while true {
            if domainSet.contains(candidate) {
                return candidate
            }
            guard let dot = candidate.firstIndex(of: ".") else { break }
            let next = candidate[candidate.index(after: dot)...]
            guard next.contains(".") else { break }
            candidate = String(next)
        }
        return nil
    }

    public static func blockedDomainMatch(for url: URL) -> String? {
        blockedDomainMatch(for: url, in: Set(blockedNavigationDomains))
    }

    public static func isUnsafeScheme(_ scheme: String) -> Bool {
        let lower = scheme.lowercased()
        return !safeNavigationSchemes.contains(lower) && !externalHandoffSchemes.contains(lower)
    }

    public static func isRiskyDownload(filename: String) -> Bool {
        let ext = (filename as NSString).pathExtension.lowercased()
        return riskyDownloadExtensions.contains(ext)
    }

    public static func loadDomainSet(from filterFiles: [URL]) -> Set<String> {
        var domains = Set<String>(blockedNavigationDomains)
        domains.reserveCapacity(260_000)
        for fileURL in filterFiles {
            guard let content = try? String(contentsOf: fileURL, encoding: .utf8) else { continue }
            content.enumerateLines { line, _ in
                var start = line.startIndex
                while start < line.endIndex && (line[start] == " " || line[start] == "\t") {
                    start = line.index(after: start)
                }
                guard start < line.endIndex else { return }
                let first = line[start]
                if first == "#" || first == "!" { return }
                let trimmed = line[start...].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                if !trimmed.isEmpty && trimmed.contains(".") {
                    domains.insert(trimmed)
                }
            }
        }
        return domains
    }
}

@MainActor
public enum ContentBlocker {
    public static let fallbackIdentifier = "com.local.EngageStudio.ad-tracker-blocker.v2"
    public static let legacyIdentifiers: [String] = [
        "com.local.EngageStudio.ad-tracker-blocker",
        "com.local.EngageStudio.ad-tracker-blocker.v2"
    ]

    /// Lightweight fallback rule list used if bundled Ad Accelerator JSON isn't present (e.g. unit tests).
    public static let rulesJSON = #"""
    [
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?doubleclick\\.net" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?googlesyndication\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?googleadservices\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?google-analytics\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?googletagmanager\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?popads\\.net" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?propellerads\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?adsterra\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?coinhive\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?hai8g\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": ".*", "if-domain": ["*youtube.com"] }, "action": { "type": "css-display-none", "selector": "ytd-display-ad-renderer, ytd-promoted-sparkles-web-renderer, ytd-in-feed-ad-layout-renderer, ytd-ad-slot-renderer, ytd-banner-promo-renderer, #masthead-ad, ytd-mealbar-promo-renderer" } },
      { "trigger": { "url-filter": ".*", "if-domain": ["*reddit.com"] }, "action": { "type": "css-display-none", "selector": "shreddit-ad-post, shreddit-comments-page-ad, shreddit-dynamic-ad-link, .promotedlink" } }
    ]
    """#

    public static var ruleCount: Int {
        guard let data = rulesJSON.data(using: .utf8),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return 0
        }
        return arr.count
    }

    /// Lightweight vanilla JS guard injected at document start to stop unprompted popunders
    /// and neutralize annoying `onbeforeunload` trap dialogs.
    public static let popupGuardScript = """
    (() => {
      if (window.__engageStudioGuardInstalled) return;
      window.__engageStudioGuardInstalled = true;

      let lastGestureTime = 0;
      const markGesture = () => { lastGestureTime = Date.now(); };
      document.addEventListener('pointerdown', markGesture, true);
      document.addEventListener('keydown', markGesture, true);
      document.addEventListener('click', markGesture, true);

      const originalOpen = window.open;
      let openCount = 0;
      let windowReset = Date.now();

      window.open = function(url, target, features) {
        const now = Date.now();
        if (now - windowReset > 4000) {
          openCount = 0;
          windowReset = now;
        }
        const recentGesture = (now - lastGestureTime) < 1200;
        const looksSpammy = openCount >= 2 || (!recentGesture && url);
        if (looksSpammy) {
          try {
            window.webkit?.messageHandlers?.engageGuard?.postMessage({
              kind: 'popup',
              url: String(url || ''),
              detail: recentGesture ? 'Blocked rapid popup burst' : 'Blocked unprompted window.open()'
            });
          } catch (_) {}
          return null;
        }
        openCount += 1;
        return originalOpen ? originalOpen.apply(this, arguments) : null;
      };

      Object.defineProperty(window, 'onbeforeunload', {
        configurable: true,
        get() { return null; },
        set(_) {}
      });
    })();
    """

    public static func locateAdAcceleratorDirectory() -> URL? {
        if let resURL = Bundle.main.resourceURL {
            let bundled = resURL.appendingPathComponent("AdAccelerator", isDirectory: true)
            if FileManager.default.fileExists(atPath: bundled.appendingPathComponent("content.js").path) {
                return bundled
            }
        }
        return nil
    }

    nonisolated public static func buildAdAcceleratorScript(
        from rootDir: URL,
        initialConfigJSON: String
    ) -> (source: String, cosmeticCount: Int)? {
        let moduleNames = [
            "core.js",
            "detector.js",
            "sites.js",
            "video-actions.js",
            "site-compat.js",
            "element-rules.js",
            "element-picker.js",
            "adaptive-core.js",
            "adaptive-elements.js"
        ]

        var modulesSource = ""
        for name in moduleNames {
            let url = rootDir.appendingPathComponent(name)
            guard let js = try? String(contentsOf: url, encoding: .utf8) else { return nil }
            modulesSource += "\n/* --- \(name) --- */\n\(js)\n"
        }

        let contentURL = rootDir.appendingPathComponent("content.js")
        guard let contentJS = try? String(contentsOf: contentURL, encoding: .utf8) else { return nil }

        let cosmeticURL = rootDir.appendingPathComponent("filters/cosmetic.json")
        let rawCosmetic = (try? String(contentsOf: cosmeticURL, encoding: .utf8)) ?? "[]"
        let cosmeticCount: Int = {
            guard let data = rawCosmetic.data(using: .utf8),
                  let arr = try? JSONSerialization.jsonObject(with: data) as? [String] else {
                return 0
            }
            return arr.count
        }()

        // Wrap unmodified Ad Accelerator modules and content.js inside an isolated closure with a
        // scoped `const chrome = ...` bridge so we never pollute `window.chrome` on the page.
        let source = """
        (() => {
          if (window.__esAdAccelLoaded) return;
          window.__esAdAccelLoaded = true;

          let currentConfig = \(initialConfigJSON);
          const cosmeticSelectors = (window === window.top) ? \(rawCosmetic) : [];
          const storageListeners = new Set();
          const messageListeners = new Set();

          const chrome = {
            runtime: {
              id: 'engage-studio-ad-accelerator',
              onMessage: {
                addListener(fn) { messageListeners.add(fn); },
                removeListener(fn) { messageListeners.delete(fn); }
              },
              async sendMessage(msg) {
                if (!msg || typeof msg !== 'object') return {};
                if (msg.type === 'page-config') return currentConfig;
                if (msg.type === 'cosmetic-rules') return { selectors: cosmeticSelectors };
                if (msg.type === 'video-report') {
                  try {
                    window.webkit?.messageHandlers?.adAccelerator?.postMessage({
                      type: 'video-report',
                      text: String(msg.text || ''),
                      videoFound: !!msg.videoFound,
                      ad: !!msg.ad,
                      host: location.hostname || ''
                    });
                  } catch (_) {}
                  return { ok: true };
                }
                return {};
              }
            },
            storage: {
              onChanged: {
                addListener(fn) { storageListeners.add(fn); },
                removeListener(fn) { storageListeners.delete(fn); }
              }
            }
          };

          document.addEventListener('__es_aa_cfg', (event) => {
            try {
              const next = typeof event.detail === 'string' ? JSON.parse(event.detail) : event.detail;
              if (next && typeof next === 'object') {
                currentConfig = next;
                for (const fn of storageListeners) {
                  try { fn({ protection: { newValue: next } }, 'local'); } catch (_) {}
                }
              }
            } catch (_) {}
          });

          \(modulesSource)

          /* --- content.js (unmodified from Ad Accelerator) --- */
          \(contentJS)
        })();
        """

        return (source, cosmeticCount)
    }

    public static func loadAdAcceleratorAssets(initialConfigJSON: String) async -> AdAcceleratorAssets? {
        guard let rootDir = locateAdAcceleratorDirectory() else { return nil }
        return await Task.detached(priority: .userInitiated) {
            let version = (try? String(contentsOf: rootDir.appendingPathComponent("version.txt"), encoding: .utf8))?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? "0.16.3"

            guard let built = buildAdAcceleratorScript(from: rootDir, initialConfigJSON: initialConfigJSON) else {
                return nil
            }

            let filtersDir = rootDir.appendingPathComponent("filters", isDirectory: true)
            let domainSet = ThreatGuard.loadDomainSet(from: [
                filtersDir.appendingPathComponent("ads.txt"),
                filtersDir.appendingPathComponent("popups.txt"),
                filtersDir.appendingPathComponent("threats.txt")
            ])

            let rulesURL = filtersDir.appendingPathComponent("wk-ads-popups-rules.json")
            let ruleListJSON = try? String(contentsOf: rulesURL, encoding: .utf8)
            var netCount = 0
            if let data = ruleListJSON?.data(using: .utf8),
               let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
                netCount = arr.count
            }

            return AdAcceleratorAssets(
                version: version,
                bundledRoot: rootDir,
                scriptSource: built.source,
                cosmeticCount: built.cosmeticCount,
                networkRuleCount: netCount,
                threatDomainSet: domainSet,
                ruleListJSON: ruleListJSON
            )
        }.value
    }

    public static func compileRuleList(identifier: String, rulesJSON: String) async -> WKContentRuleList? {
        guard let store = WKContentRuleListStore.default() else { return nil }
        for legacy in legacyIdentifiers where legacy != identifier {
            try? await store.removeContentRuleList(forIdentifier: legacy)
        }
        return try? await store.compileContentRuleList(
            forIdentifier: identifier,
            encodedContentRuleList: rulesJSON
        )
    }

    public static func loadFallbackRuleList() async -> WKContentRuleList? {
        await compileRuleList(identifier: fallbackIdentifier, rulesJSON: rulesJSON)
    }
}
