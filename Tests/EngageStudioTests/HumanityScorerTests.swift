import XCTest
@testable import EngageStudio

final class HumanityScorerTests: XCTestCase {
    func testScrubRemovesEmDashesCurlyQuotesAndMetaChatter() {
        let messy = """
        Here's a draft:

        “Honestly” — it’s a solid setup\u{200B}—and way faster.


        """
        let cleaned = HumanityScorer.scrub(messy)
        XCTAssertFalse(cleaned.contains("—"))
        XCTAssertFalse(cleaned.contains("“"))
        XCTAssertFalse(cleaned.contains("’"))
        XCTAssertFalse(cleaned.contains("\u{200B}"))
        XCTAssertFalse(cleaned.lowercased().hasPrefix("here's a draft"))
        XCTAssertEqual(cleaned, "\"Honestly\", it's a solid setup, and way faster.")
    }

    func testAnalyzePenalizesAITells() {
        let robotic = """
        Great post! In today's fast-paced landscape, it's important to note that we must delve into the nuanced tapestry — moreover, this seamless synergy is a game-changer! Hope this helps!
        """
        let human = """
        yeah forcing the failing case first is the move tbh. saved me a bunch of times. still gotta watch the test diff though so the model doesn't sneak in a weaker assertion.
        """
        let roboticReport = HumanityScorer.analyze(robotic)
        let humanReport = HumanityScorer.analyze(human)

        XCTAssertLessThan(roboticReport.score, 60)
        XCTAssertFalse(roboticReport.flags.isEmpty)
        XCTAssertGreaterThanOrEqual(humanReport.score, 95)
    }
}
