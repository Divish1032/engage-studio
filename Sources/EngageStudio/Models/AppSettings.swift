import Foundation

public struct AppSettings: Codable, Equatable, Sendable {
    public var agyPathOverride: String
    public var autoScrubArtifacts: Bool
    public var defaultPlatformId: String
    public var defaultTwoPassHumanize: Bool
    public var effortLevel: String
    public var selectedModel: String

    public static let defaultValue = AppSettings(
        agyPathOverride: "",
        autoScrubArtifacts: true,
        defaultPlatformId: "reddit",
        defaultTwoPassHumanize: true,
        effortLevel: "high",
        selectedModel: "gemini-4-neon-high"
    )

    public static let availableEffortLevels = [
        "none", "low", "medium", "high", "xhigh", "max"
    ]

    public init(
        agyPathOverride: String = "",
        autoScrubArtifacts: Bool = true,
        defaultPlatformId: String = "reddit",
        defaultTwoPassHumanize: Bool = true,
        effortLevel: String = "high",
        selectedModel: String = "gemini-4-neon-high"
    ) {
        self.agyPathOverride = agyPathOverride
        self.autoScrubArtifacts = autoScrubArtifacts
        self.defaultPlatformId = defaultPlatformId
        self.defaultTwoPassHumanize = defaultTwoPassHumanize
        self.effortLevel = effortLevel
        self.selectedModel = selectedModel
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.agyPathOverride = try container.decodeIfPresent(String.self, forKey: .agyPathOverride) ?? ""
        self.autoScrubArtifacts = try container.decodeIfPresent(Bool.self, forKey: .autoScrubArtifacts) ?? true
        self.defaultPlatformId = try container.decodeIfPresent(String.self, forKey: .defaultPlatformId) ?? "reddit"
        self.defaultTwoPassHumanize = try container.decodeIfPresent(Bool.self, forKey: .defaultTwoPassHumanize) ?? true
        self.effortLevel = try container.decodeIfPresent(String.self, forKey: .effortLevel) ?? "high"
        self.selectedModel = try container.decodeIfPresent(String.self, forKey: .selectedModel) ?? "gemini-4-neon-high"
    }
}
