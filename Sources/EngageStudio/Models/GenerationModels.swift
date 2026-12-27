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

public enum NewPostBasis: String, CaseIterable, Identifiable, Sendable {
    case channel
    case post
    case scratch

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .channel: return "This Channel"
        case .post: return "Open Post"
        case .scratch: return "From Scratch"
        }
    }

    public var symbolName: String {
        switch self {
        case .channel: return "rectangle.stack"
        case .post: return "doc.text"
        case .scratch: return "square.and.pencil"
        }
    }
}

public enum PostFormat: String, CaseIterable, Identifiable, Sendable {
    case discussion
    case question
    case experience
    case hotTake
    case showAndTell
    case breakdown

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .discussion: return "Discussion"
        case .question: return "Question"
        case .experience: return "Experience"
        case .hotTake: return "Hot Take"
        case .showAndTell: return "Show & Tell"
        case .breakdown: return "Tips / Breakdown"
        }
    }

    public var promptGuidance: String {
        switch self {
        case .discussion:
            return "Open an authentic peer discussion around one specific observation and invite grounded perspectives."
        case .question:
            return "Ask one clear, concrete question with enough real context that experienced readers can give useful answers."
        case .experience:
            return "Share a specific first-hand experience, workflow, or lesson learned with concrete details rather than generic advice."
        case .hotTake:
            return "Make one sharp, defensible contrarian or understated observation grounded in real trade-offs, without rage-bait."
        case .showAndTell:
            return "Present something you built, tested, or discovered clearly and modestly — what problem it solves and what worked or surprised you."
        case .breakdown:
            return "Share a concise practical takeaway or breakdown from real usage, kept conversational (no bloated listicles)."
        }
    }
}

public struct TopicSuggestion: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var title: String
    public var angle: String
    public var format: String

    public init(id: UUID = UUID(), title: String, angle: String, format: String = "Discussion") {
        self.id = id
        self.title = title
        self.angle = angle
        self.format = format
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        self.title = try c.decode(String.self, forKey: .title)
        self.angle = try c.decodeIfPresent(String.self, forKey: .angle) ?? ""
        self.format = try c.decodeIfPresent(String.self, forKey: .format) ?? "Discussion"
    }
}

public struct GenerationRequest: Sendable {
    public let kind: DraftKind
    public let platform: Platform
    public let context: PageContext
    public let manualContext: String
    public let communityOverride: String
    public let targetCommentId: String?
    public let newPostBasis: NewPostBasis
    public let selectedFeedPost: FeedPostPreview?
    public let postTopic: String
    public let postFormat: PostFormat?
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
        targetCommentId: String? = nil,
        newPostBasis: NewPostBasis = .channel,
        selectedFeedPost: FeedPostPreview? = nil,
        postTopic: String = "",
        postFormat: PostFormat? = nil,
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
        self.targetCommentId = targetCommentId
        self.newPostBasis = newPostBasis
        self.selectedFeedPost = selectedFeedPost
        self.postTopic = postTopic
        self.postFormat = postFormat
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
