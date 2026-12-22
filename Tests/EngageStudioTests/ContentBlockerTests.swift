import XCTest
@testable import EngageStudio

final class ContentBlockerTests: XCTestCase {
    @MainActor
    func testFallbackRulesJSONIsValidWebKitRuleSchema() throws {
        let data = try XCTUnwrap(ContentBlocker.rulesJSON.data(using: .utf8))
        let rules = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [[String: Any]])
        XCTAssertGreaterThanOrEqual(rules.count, 10)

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
            "https://linkvertise.com/123/abc",
            "https://hai8g.com/afu.php?zoneid=10497589"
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
            "https://luciferdonghua.in/"
        ]
        for raw in goodURLs {
            let url = URL(string: raw)!
            XCTAssertNil(ThreatGuard.blockedDomainMatch(for: url), "Expected \(raw) to be allowed")
        }
    }

    func testThreatGuardDomainSetLoaderAndSubdomainWalk() throws {
        let tempFile = FileManager.default.temporaryDirectory
            .appendingPathComponent("test-domains-\(UUID().uuidString).txt")
        defer { try? FileManager.default.removeItem(at: tempFile) }
        try """
        # comment line
        ! adblock comment
        bad-ad-tracker.example
        evil-popup.test
        """.write(to: tempFile, atomically: true, encoding: .utf8)

        let set = ThreatGuard.loadDomainSet(from: [tempFile])
        XCTAssertEqual(
            ThreatGuard.blockedDomainMatch(for: URL(string: "https://a.b.bad-ad-tracker.example/x")!, in: set),
            "bad-ad-tracker.example"
        )
        XCTAssertNil(
            ThreatGuard.blockedDomainMatch(for: URL(string: "https://safe-site.example/")!, in: set)
        )
    }

    @MainActor
    func testAdAcceleratorScriptBundleWrapsContentJSWithoutGlobalChromeLeak() throws {
        let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("Resources/AdAccelerator", isDirectory: true)
        guard FileManager.default.fileExists(atPath: root.appendingPathComponent("content.js").path) else {
            throw XCTSkip("Resources/AdAccelerator not present in test working directory.")
        }

        let built = try XCTUnwrap(
            ContentBlocker.buildAdAcceleratorScript(
                from: root,
                initialConfigJSON: #"{"enabled":true,"cosmetics":true,"videoSettings":{"enabled":true,"speed":4,"preferSkip":true}}"#
            )
        )
        XCTAssertGreaterThan(built.cosmeticCount, 10_000)
        XCTAssertTrue(built.source.contains("const chrome = {"))
        XCTAssertTrue(built.source.contains("SiteCompatibility"))
        XCTAssertTrue(built.source.contains("Please turn off your ad blocker"))
        XCTAssertFalse(built.source.contains("window.chrome ="))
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
