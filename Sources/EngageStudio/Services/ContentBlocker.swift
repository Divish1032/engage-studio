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

public enum ThreatGuard {
    /// Known ad, popunder, malvertising, tracking, and cryptominer domains blocked at navigation time
    /// (in addition to WebKit's native WKContentRuleList for subresources).
    public static let blockedNavigationDomains: [String] = [
        // Popunder / aggressive ad-redirect / malvertising networks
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
        // Cryptominers
        "coinhive.com", "coin-hive.com", "crypto-loot.com", "cryptoloot.pro",
        "jsecoin.com", "authedmine.com", "mineralt.io", "webminepool.com",
        "minero.cc", "deepminer.com", "ppoi.org", "monerominer.rocks",
        // Aggressive click/tracker redirectors
        "adf.ly", "bc.vc", "ouo.io", "sh.st", "shortest.com",
        "linkvertise.com", "adfly.com"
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

    public static func blockedDomainMatch(for url: URL) -> String? {
        guard let host = url.host?.lowercased() else { return nil }
        for domain in blockedNavigationDomains {
            if host == domain || host.hasSuffix("." + domain) {
                return domain
            }
        }
        return nil
    }

    public static func isUnsafeScheme(_ scheme: String) -> Bool {
        let lower = scheme.lowercased()
        return !safeNavigationSchemes.contains(lower) && !externalHandoffSchemes.contains(lower)
    }

    public static func isRiskyDownload(filename: String) -> Bool {
        let ext = (filename as NSString).pathExtension.lowercased()
        return riskyDownloadExtensions.contains(ext)
    }
}

@MainActor
public enum ContentBlocker {
    public static let identifier = "com.local.EngageStudio.ad-tracker-blocker.v2"
    public static let legacyIdentifier = "com.local.EngageStudio.ad-tracker-blocker"

    // Pure WebKit WKContentRuleList JSON (zero external libraries).
    // Covers major ad networks, popunder/malvertising domains, analytics/tracking pixels,
    // cryptominers, plus conservative cosmetic CSS hiding that preserves video playback.
    public static let rulesJSON = #"""
    [
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?doubleclick\\.net" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?googlesyndication\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?googleadservices\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?adservice\\.google\\." }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?google-analytics\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?googletagmanager\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?googletagservices\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?amazon-adsystem\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?adnxs\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?criteo\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?criteo\\.net" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?taboola\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?outbrain\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?pubmatic\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?rubiconproject\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?openx\\.net" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?casalemedia\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?media\\.net" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?sharethrough\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?teads\\.tv" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?mgid\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?revcontent\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?zergnet\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?advertising\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?adroll\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?adsrvr\\.org" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?adform\\.net" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?moatads\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?doubleverify\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?serving-sys\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?smartadserver\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?3lift\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?indexww\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?bidswitch\\.net" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?demdex\\.net" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?krxd\\.net" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?bluekai\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?rlcdn\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?tapad\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?popads\\.net" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?popcash\\.net" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?propellerads\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?adsterra\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?exoclick\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?juicyads\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?hilltopads\\.net" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?trafficjunky\\.net" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?trafficstars\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?clickadu\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?bidvertiser\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?revenuehits\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?adcash\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?onclickads\\.net" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?onclickmax\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?highperformanceformat\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?profitabledisplaynetwork\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?topcreativeformat\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?effectivegatecpm\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?ad-maven\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?admaven\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?pushub\\.net" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?exdynsrv\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?realsrv\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?magsrv\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?scorecardresearch\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?hotjar\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?quantserve\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?fullstory\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?clarity\\.ms" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?mixpanel\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?amplitude\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?segment\\.io" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?segment\\.com/v1/" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?chartbeat\\.net" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?newrelic\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?nr-data\\.net" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?ads-twitter\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?static\\.ads-twitter\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?snap\\.licdn\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?analytics\\.tiktok\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?connect\\.facebook\\.net/.*/fbevents\\.js" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?facebook\\.com/tr" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?events\\.redditmedia\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?alb\\.reddit\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?pixel\\.reddit\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?branch\\.io" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?appsflyer\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?adjust\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?coinhive\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?coin-hive\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?crypto-loot\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?cryptoloot\\.pro" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?jsecoin\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?authedmine\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?mineralt\\.io" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?webminepool\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?minero\\.cc" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?youtube\\.com/pagead/" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?youtube\\.com/api/stats/ads" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?youtube\\.com/ptracking" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\.)?youtube\\.com/youtubei/v1/log_event" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": ".*", "if-domain": ["*youtube.com"] }, "action": { "type": "css-display-none", "selector": "ytd-display-ad-renderer, ytd-promoted-sparkles-web-renderer, ytd-in-feed-ad-layout-renderer, ytd-ad-slot-renderer, ytd-banner-promo-renderer, #masthead-ad, ytd-mealbar-promo-renderer" } },
      { "trigger": { "url-filter": ".*", "if-domain": ["*reddit.com"] }, "action": { "type": "css-display-none", "selector": "shreddit-ad-post, shreddit-comments-page-ad, shreddit-dynamic-ad-link, .promotedlink" } },
      { "trigger": { "url-filter": ".*" }, "action": { "type": "css-display-none", "selector": "ins.adsbygoogle, [id^='google_ads_iframe'], .taboola-container, .OUTBRAIN, [data-ad-slot], [aria-label='Advertisement']" } }
    ]
    """#

    public static var ruleCount: Int {
        guard let data = rulesJSON.data(using: .utf8),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return 0
        }
        return arr.count
    }

    /// Lightweight vanilla JS guard injected at document start to prevent aggressive
    /// non-gesture popunders and tab-closing `beforeunload` trap dialogs.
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

      // Neutralize beforeunload scam/trap prompts while keeping normal navigation fluid.
      Object.defineProperty(window, 'onbeforeunload', {
        configurable: true,
        get() { return null; },
        set(_) {}
      });
    })();
    """

    public static func loadRuleList() async -> WKContentRuleList? {
        guard let store = WKContentRuleListStore.default() else { return nil }
        // Clean up legacy rule list if present so old rules don't duplicate.
        try? await store.removeContentRuleList(forIdentifier: legacyIdentifier)
        return try? await store.compileContentRuleList(
            forIdentifier: identifier,
            encodedContentRuleList: rulesJSON
        )
    }
}
