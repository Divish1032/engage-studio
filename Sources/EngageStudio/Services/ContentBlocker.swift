import Foundation
import WebKit

@MainActor
public enum ContentBlocker {
    public static let identifier = "com.local.EngageStudio.ad-tracker-blocker"

    // Lightweight, login-safe blocklist covering common third-party ad/tracker domains.
    public static let rulesJSON = """
    [
      { "trigger": { "url-filter": "^https?://([^/]+\\\\.)?doubleclick\\\\.net" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\\\.)?googlesyndication\\\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\\\.)?googleadservices\\\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\\\.)?google-analytics\\\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\\\.)?googletagmanager\\\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\\\.)?amazon-adsystem\\\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\\\.)?adnxs\\\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\\\.)?criteo\\\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\\\.)?taboola\\\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\\\.)?outbrain\\\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\\\.)?scorecardresearch\\\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\\\.)?hotjar\\\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\\\.)?quantserve\\\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\\\.)?ads-twitter\\\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\\\.)?snap\\\\.licdn\\\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\\\.)?analytics\\\\.tiktok\\\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\\\.)?events\\\\.redditmedia\\\\.com" }, "action": { "type": "block" } },
      { "trigger": { "url-filter": "^https?://([^/]+\\\\.)?alb\\\\.reddit\\\\.com" }, "action": { "type": "block" } }
    ]
    """

    public static func loadRuleList() async -> WKContentRuleList? {
        guard let store = WKContentRuleListStore.default() else { return nil }
        return await withCheckedContinuation { continuation in
            store.compileContentRuleList(
                forIdentifier: identifier,
                encodedContentRuleList: rulesJSON
            ) { ruleList, _ in
                continuation.resume(returning: ruleList)
            }
        }
    }
}
