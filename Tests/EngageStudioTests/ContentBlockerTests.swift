import XCTest
@testable import EngageStudio

final class ContentBlockerTests: XCTestCase {
    @MainActor
    func testRulesJSONIsValidWebKitRuleSchema() throws {
        let data = try XCTUnwrap(ContentBlocker.rulesJSON.data(using: .utf8))
        let rules = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [[String: Any]])
        XCTAssertGreaterThanOrEqual(rules.count, 80)

        for (index, rule) in rules.enumerated() {
            let trigger = try XCTUnwrap(rule["trigger"] as? [String: Any], "Rule \(index) missing trigger")
            let action = try XCTUnwrap(rule["action"] as? [String: Any], "Rule \(index) missing action")
            XCTAssertNotNil(trigger["url-filter"] as? String, "Rule \(index) missing url-filter")
            let actionType = try XCTUnwrap(action["type"] as? String, "Rule \(index) missing action.type")
            XCTAssertTrue(["block", "css-display-none", "ignore-previous-rules"].contains(actionType))
            if actionType == "css-display-none" {
                XCTAssertNotNil(action["selector"] as? String, "Rule \(index) missing selector")
            }
        }
        XCTAssertEqual(ContentBlocker.ruleCount, rules.count)
    }

    func testThreatGuardBlocksMaliciousPopunderAndMinerDomains() {
        let badURLs = [
            "https://popads.net/click?id=123",
            "https://cdn.propellerads.com/script.js",
            "https://sub.coinhive.com/lib/coinhive.min.js",
            "https://doubleclick.net/pixel",
            "https://linkvertise.com/123/abc"
        ]
        for raw in badURLs {
            let url = URL(string: raw)!
            XCTAssertNotNil(ThreatGuard.blockedDomainMatch(for: url), "Expected \(raw) to be blocked")
        }

        let goodURLs = [
            "https://www.youtube.com/watch?v=dQw4w9WgXcQ",
            "https://www.reddit.com/r/OpenAI/",
            "https://news.ycombinator.com",
            "https://github.com/apple/swift",
            "https://en.wikipedia.org/wiki/Swift_(programming_language)"
        ]
        for raw in goodURLs {
            let url = URL(string: raw)!
            XCTAssertNil(ThreatGuard.blockedDomainMatch(for: url), "Expected \(raw) to be allowed")
        }
    }

    func testThreatGuardSchemesAndRiskyDownloads() {
        XCTAssertTrue(ThreatGuard.isUnsafeScheme("javascript"))
        XCTAssertTrue(ThreatGuard.isUnsafeScheme("vbscript"))
        XCTAssertTrue(ThreatGuard.isUnsafeScheme("file"))
        XCTAssertFalse(ThreatGuard.isUnsafeScheme("https"))
        XCTAssertFalse(ThreatGuard.isUnsafeScheme("http"))
        XCTAssertFalse(ThreatGuard.isUnsafeScheme("mailto"))

        XCTAssertTrue(ThreatGuard.isRiskyDownload(filename: "installer.dmg"))
        XCTAssertTrue(ThreatGuard.isRiskyDownload(filename: "setup.PKG"))
        XCTAssertTrue(ThreatGuard.isRiskyDownload(filename: "payload.exe"))
        XCTAssertTrue(ThreatGuard.isRiskyDownload(filename: "script.sh"))
        XCTAssertFalse(ThreatGuard.isRiskyDownload(filename: "report.pdf"))
        XCTAssertFalse(ThreatGuard.isRiskyDownload(filename: "clip.mp4"))
        XCTAssertFalse(ThreatGuard.isRiskyDownload(filename: "photo.png"))
    }

    func testAllowlistMatchingHandlesSubdomainsAndWWW() {
        let allowlist: Set<String> = ["example.com"]
        XCTAssertTrue(ThreatGuard.isHostAllowlisted("example.com", allowlist: allowlist))
        XCTAssertTrue(ThreatGuard.isHostAllowlisted("www.example.com", allowlist: allowlist))
        XCTAssertTrue(ThreatGuard.isHostAllowlisted("sub.example.com", allowlist: allowlist))
        XCTAssertFalse(ThreatGuard.isHostAllowlisted("notexample.com", allowlist: allowlist))
    }
}
