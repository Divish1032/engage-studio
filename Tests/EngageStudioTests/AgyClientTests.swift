import XCTest
@testable import EngageStudio

final class AgyClientTests: XCTestCase {
    func testOmitsEffortFlagWhenModelHasEmbeddedEffortSuffix() {
        let args = AgyClient.buildPrintArguments(
            prompt: "Write a reply",
            model: "gemini-4-neon-high",
            effortLevel: "low",
            jsonSchema: "{\"type\":\"object\"}"
        )
        XCTAssertTrue(args.contains("--print=Write a reply"))
        XCTAssertTrue(args.contains("gemini-4-neon-high"))
        XCTAssertFalse(args.contains("--effort"))
        XCTAssertTrue(args.contains("--json-schema"))
    }

    func testIncludesEffortFlagForNonSuffixedModel() {
        let args = AgyClient.buildPrintArguments(
            prompt: "Draft something",
            model: "gemini-pro-orchestrator",
            effortLevel: "medium"
        )
        XCTAssertTrue(args.contains("--effort"))
        XCTAssertTrue(args.contains("medium"))
    }

    func testParsesModelsOutputWithSpinnerFrames() {
        let sample = """
        \r⠋ Fetching available models...\r⠙ Fetching available models...\rgemini-4-neon-high            Gemini Neon (High)
        gemini-4-neon-low             Gemini Neon (Low)
        claude-sonnet-5-5-high        Claude Sonnet 5.5 (High)
        """
        let parsed = AgyClient.parseModelsOutput(sample)
        XCTAssertEqual(parsed.count, 3)
        XCTAssertEqual(parsed[0].id, "gemini-4-neon-high")
        XCTAssertEqual(parsed[0].displayName, "Gemini Neon (High)")
        XCTAssertEqual(parsed[2].id, "claude-sonnet-5-5-high")
    }

    func testParsesPrintJSONAndStructuredOutput() throws {
        let raw = """
        {"conversation_id":"abc","status":"SUCCESS","response":"","duration_seconds":2.5,"structured_output":{"variants":[{"label":"Direct","body":"hi"}]}}
        """
        let parsed = try AgyClient.parsePrintJSON(raw)
        XCTAssertEqual(parsed.status, "SUCCESS")
        XCTAssertEqual(parsed.durationSeconds, 2.5)
        XCTAssertNotNil(parsed.structuredOutputData)
    }

    func testDetectsAgyBinaryPathPriority() {
        let paths = AgyClient.candidateSearchPaths(pathOverride: "/custom/path/agy", environment: ["PATH": "/bin:/usr/local/bin"])
        XCTAssertEqual(paths.first, "/custom/path/agy")
        XCTAssertTrue(paths.contains("/Applications/Gemini.app/Contents/Helpers/agy"))
    }
}
