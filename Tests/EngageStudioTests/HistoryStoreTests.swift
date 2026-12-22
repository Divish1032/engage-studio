import XCTest
@testable import EngageStudio

@MainActor
final class HistoryStoreTests: XCTestCase {
    private func makeTempStore() -> (HistoryStore, URL) {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("EngageStudioHistory-\(UUID().uuidString)", isDirectory: true)
        let file = dir.appendingPathComponent("history.json")
        return (HistoryStore(fileURL: file), dir)
    }

    func testRecordDeduplicatesUpdatesTitleAndPersists() throws {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let url1 = URL(string: "https://www.reddit.com#top")!
        let url2 = URL(string: "https://www.reddit.com/")!
        store.recordVisit(url: url1, title: "Loading...")
        store.recordVisit(url: url2, title: "Reddit - Dive into anything")

        XCTAssertEqual(store.entries.count, 1)
        XCTAssertEqual(store.entries[0].visitCount, 2)
        XCTAssertEqual(store.entries[0].host, "reddit.com")
        XCTAssertEqual(store.entries[0].title, "Reddit - Dive into anything")

        store.persistNow()
        let reloaded = HistoryStore(fileURL: dir.appendingPathComponent("history.json"))
        XCTAssertEqual(reloaded.entries.count, 1)
        XCTAssertEqual(reloaded.entries[0].visitCount, 2)
        XCTAssertEqual(reloaded.entries[0].title, "Reddit - Dive into anything")
    }

    func testMostVisitedAndRecentSitesRanking() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        store.recordVisit(url: URL(string: "https://news.ycombinator.com/")!, title: "Hacker News")
        store.recordVisit(url: URL(string: "https://www.youtube.com/")!, title: "YouTube")
        store.recordVisit(url: URL(string: "https://www.youtube.com/watch?v=abc")!, title: "Cool Video")
        store.recordVisit(url: URL(string: "https://www.youtube.com/watch?v=abc")!, title: "Cool Video")
        store.recordVisit(url: URL(string: "https://github.com/apple/swift")!, title: "Swift")

        let top = store.mostVisitedSites(limit: 8)
        XCTAssertEqual(top.first?.host, "youtube.com")
        XCTAssertEqual(top.first?.totalVisits, 3)
        // Should prefer root URL for representative link when present
        XCTAssertEqual(top.first?.url, "https://www.youtube.com/")

        let recent = store.recentSites(limit: 8)
        XCTAssertEqual(recent.first?.host, "github.com")
    }

    func testSuggestionsFilterAndDeletion() {
        let (store, dir) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        store.recordVisit(url: URL(string: "https://www.reddit.com/r/OpenAI/")!, title: "r/OpenAI")
        store.recordVisit(url: URL(string: "https://news.ycombinator.com/")!, title: "Hacker News")
        store.recordVisit(url: URL(string: "https://github.com/apple/swift")!, title: "apple/swift")

        XCTAssertEqual(store.suggestions(for: "open").first?.host, "reddit.com")
        XCTAssertEqual(store.suggestions(for: "apple swift").first?.host, "github.com")
        XCTAssertEqual(store.suggestions(for: "hacker").first?.host, "news.ycombinator.com")
        XCTAssertEqual(store.suggestions(for: "").count, 3)

        store.removeHost("reddit.com")
        XCTAssertEqual(store.suggestions(for: "open").count, 0)

        store.clearAll()
        XCTAssertTrue(store.entries.isEmpty)
    }
}
