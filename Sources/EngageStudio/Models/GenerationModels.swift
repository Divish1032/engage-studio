import Foundation

public struct AgyModelOption: Identifiable, Hashable, Sendable {
    public let id: String
    public let displayName: String

    public init(id: String, displayName: String) {
        self.id = id
        self.displayName = displayName
    }

    public var embeddedEffortSuffix: String? {
        for suffix in ["-xhigh", "-high", "-medium", "-low", "-none", "-max"] {
            if id.lowercased().hasSuffix(suffix) {
                return String(suffix.dropFirst())
            }
        }
        return nil
    }
}

public struct HumanityReport: Equatable, Sendable {
    public let score: Int
    public let flags: [String]

    public var tierLabel: String {
        if score >= 85 { return "Very Human" }
        if score >= 65 { return "Mostly Natural" }
        return "Needs Polish"
    }
}

public struct GenerationRequest: Sendable {
    public let kind: DraftKind
    public let platform: Platform
    public let context: PageContext
    public let manualContext: String
    public let communityOverride: String
    public let persona: Persona
    public let tones: [String]
    public let steeringPrompt: String
    public let twoPassHumanize: Bool
    public let scrubArtifacts: Bool
    public let model: String
    public let effortLevel: String
    public let agyPathOverride: String

    public init(
        kind: DraftKind,
        platform: Platform,
        context: PageContext,
        manualContext: String,
        communityOverride: String,
        persona: Persona,
        tones: [String],
        steeringPrompt: String,
        twoPassHumanize: Bool,
        scrubArtifacts: Bool,
        model: String,
        effortLevel: String,
        agyPathOverride: String
    ) {
        self.kind = kind
        self.platform = platform
        self.context = context
        self.manualContext = manualContext
        self.communityOverride = communityOverride
        self.persona = persona
        self.tones = tones
        self.steeringPrompt = steeringPrompt
        self.twoPassHumanize = twoPassHumanize
        self.scrubArtifacts = scrubArtifacts
        self.model = model
        self.effortLevel = effortLevel
        self.agyPathOverride = agyPathOverride
    }
}

public struct GenerationResult: Sendable {
    public let alternates: [DraftAlternate]
    public let humanityScores: [UUID: HumanityReport]
    public let usedModel: String
    public let usedTwoPass: Bool
    public let durationSeconds: Double
    public let rawBinaryPath: String
}

public enum GenerationPhase: Equatable, Sendable {
    case idle
    case drafting
    case humanizing
    case scoring
}

public enum InsertOutcome: Equatable, Sendable {
    case inserted(selector: String)
    case copiedFallback(reason: String)
    case failed(String)
}
