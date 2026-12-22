import XCTest
@testable import EngageStudio

final class SchemaCompatibilityTests: XCTestCase {
    private var copiedFixturesDir: URL? {
        guard let path = ProcessInfo.processInfo.environment["ENGAGE_STUDIO_FIXTURES_DIR"],
              !path.isEmpty else {
            return nil
        }
        return URL(fileURLWithPath: path)
    }

    func testDecodeAndRoundTripEmbeddedFixtures() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("EngageStudioTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = DataStore(baseDirectory: tempDir)
        let settingsJSON = """
        {
          "agyPathOverride" : "",
          "autoScrubArtifacts" : true,
          "defaultPlatformId" : "reddit",
          "defaultTwoPassHumanize" : true,
          "effortLevel" : "high",
          "selectedModel" : "gemini-4-neon-high"
        }
        """
        let draftsJSON = """
        [
          {
            "alternates" : [
              {
                "body" : "reply body",
                "id" : "C53F1940-02FA-40F6-B4A7-5F82A2574C81",
                "label" : "Main Draft"
              }
            ],
            "body" : "reply body",
            "community" : "r\\/OpenAI",
            "createdAt" : "2026-12-17T13:53:19Z",
            "humanityScore" : 100,
            "id" : "5F195185-94E8-4935-B01F-5EB557517634",
            "kind" : "reply",
            "personaId" : "everyday-redditor",
            "personaName" : "Everyday Redditor",
            "platformId" : "reddit",
            "platformName" : "Reddit",
            "sourceURL" : "https:\\/\\/www.reddit.com\\/r\\/OpenAI\\/comments\\/abc\\/",
            "title" : "",
            "tones" : ["Casual", "Direct"],
            "updatedAt" : "2026-12-17T13:53:19Z"
          },
          {
            "alternates" : [
              {
                "body" : "post body",
                "id" : "CB1A8D37-1A50-4A5A-82BF-3ABBEF50089D",
                "label" : "Direct",
                "title" : "Post title"
              }
            ],
            "body" : "post body",
            "community" : "r\\/OpenAI\\/",
            "createdAt" : "2026-12-17T12:52:45Z",
            "humanityScore" : 100,
            "id" : "63DFED01-7C3E-4299-BF0E-793EB5EC4E07",
            "kind" : "newPost",
            "personaId" : "dry-tech-insider",
            "personaName" : "Dry Tech Insider",
            "platformId" : "reddit",
            "platformName" : "Reddit",
            "sourceURL" : "",
            "title" : "Post title",
            "tones" : ["Technical", "Direct"],
            "updatedAt" : "2026-12-17T12:52:45Z"
          }
        ]
        """

        try settingsJSON.write(to: store.settingsURL, atomically: true, encoding: .utf8)
        try draftsJSON.write(to: store.draftsURL, atomically: true, encoding: .utf8)
        try "[]".write(to: store.seenNotificationsURL, atomically: true, encoding: .utf8)
        try store.savePlatforms(Platform.builtInPlatforms)

        let snapshot = store.loadAll()
        XCTAssertTrue(snapshot.warnings.isEmpty)
        XCTAssertEqual(snapshot.settings.selectedModel, "gemini-4-neon-high")
        XCTAssertEqual(snapshot.platforms.count, 6)
        XCTAssertEqual(snapshot.drafts.count, 2)
        XCTAssertNil(snapshot.drafts[0].alternates[0].title)
        XCTAssertEqual(snapshot.drafts[1].alternates[0].title, "Post title")
        XCTAssertEqual(snapshot.seenNotifications, [])

        // Verify saving preserves exact reply vs newPost alternate title omission.
        try store.saveDrafts(snapshot.drafts)
        let reEncoded = try Data(contentsOf: store.draftsURL)
        let rawArray = try JSONSerialization.jsonObject(with: reEncoded) as? [[String: Any]]
        let replyAlts = rawArray?[0]["alternates"] as? [[String: Any]]
        XCTAssertNil(replyAlts?[0]["title"])
        let postAlts = rawArray?[1]["alternates"] as? [[String: Any]]
        XCTAssertEqual(postAlts?[0]["title"] as? String, "Post title")
    }

    func testDecodeCopiedRealUserDataFixtures() throws {
        guard let fixturesDir = copiedFixturesDir,
              FileManager.default.fileExists(atPath: fixturesDir.appendingPathComponent("drafts.json").path) else {
            throw XCTSkip("Set ENGAGE_STUDIO_FIXTURES_DIR to a directory containing copied JSON fixtures.")
        }

        // Copy into an isolated temp directory so even the source fixture copies are never mutated.
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("EngageStudioRealCopy-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        for name in ["settings.json", "platforms.json", "drafts.json", "seen-notifications.json"] {
            try FileManager.default.copyItem(
                at: fixturesDir.appendingPathComponent(name),
                to: tempDir.appendingPathComponent(name)
            )
        }

        let store = DataStore(baseDirectory: tempDir)
        let snapshot = store.loadAll()
        XCTAssertEqual(snapshot.warnings, [], "Expected zero decode warnings: \(snapshot.warnings)")
        XCTAssertEqual(snapshot.settings.defaultPlatformId, "reddit")
        XCTAssertEqual(snapshot.settings.selectedModel, "gemini-4-neon-high")
        XCTAssertEqual(snapshot.settings.effortLevel, "high")
        XCTAssertEqual(snapshot.platforms.count, 6)
        XCTAssertEqual(snapshot.drafts.count, 10)
        XCTAssertEqual(snapshot.seenNotifications, [])

        // All 10 existing human-style drafts should score strongly human.
        for draft in snapshot.drafts {
            let report = HumanityScorer.analyze(draft.body)
            XCTAssertGreaterThanOrEqual(report.score, 90, "Draft \(draft.id) scored unexpectedly low: \(report)")
        }

        // Round-trip encode/decode on temp copy.
        try store.saveSettings(snapshot.settings)
        try store.savePlatforms(snapshot.platforms)
        try store.saveDrafts(snapshot.drafts)
        try store.saveSeenNotifications(snapshot.seenNotifications)

        let reloaded = store.loadAll()
        XCTAssertEqual(reloaded.warnings, [])
        XCTAssertEqual(reloaded.settings, snapshot.settings)
        XCTAssertEqual(reloaded.platforms, snapshot.platforms)
        XCTAssertEqual(reloaded.drafts, snapshot.drafts)
    }

    func testCorruptFileCreatesBackupAndDoesNotCrash() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("EngageStudioCorrupt-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = DataStore(baseDirectory: tempDir)
        try "{ not valid json".write(to: store.draftsURL, atomically: true, encoding: .utf8)

        let snapshot = store.loadAll()
        XCTAssertEqual(snapshot.drafts, [])
        XCTAssertEqual(snapshot.warnings.count, 1)

        let files = try FileManager.default.contentsOfDirectory(atPath: tempDir.path)
        XCTAssertTrue(files.contains(where: { $0.hasPrefix("drafts.backup-") }))
    }
}
