import Foundation

public enum DraftKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case reply
    case newPost

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .reply: return "Reply"
        case .newPost: return "New Post"
        }
    }

    public var symbolName: String {
        switch self {
        case .reply: return "arrowshape.turn.up.left.fill"
        case .newPost: return "square.and.pencil"
        }
    }
}

public struct DraftAlternate: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var label: String
    public var body: String
    public var title: String?

    public init(id: UUID = UUID(), label: String, body: String, title: String? = nil) {
        self.id = id
        self.label = label
        self.body = body
        self.title = title
    }
}

public struct Draft: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var kind: DraftKind
    public var platformId: String
    public var platformName: String
    public var community: String
    public var sourceURL: String
    public var title: String
    public var body: String
    public var alternates: [DraftAlternate]
    public var tones: [String]
    public var personaId: String
    public var personaName: String
    public var humanityScore: Int
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        kind: DraftKind,
        platformId: String,
        platformName: String,
        community: String,
        sourceURL: String,
        title: String,
        body: String,
        alternates: [DraftAlternate],
        tones: [String],
        personaId: String,
        personaName: String,
        humanityScore: Int,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.kind = kind
        self.platformId = platformId
        self.platformName = platformName
        self.community = community
        self.sourceURL = sourceURL
        self.title = title
        self.body = body
        self.alternates = alternates
        self.tones = tones
        self.personaId = personaId
        self.personaName = personaName
        self.humanityScore = humanityScore
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(UUID.self, forKey: .id)
        self.kind = try c.decodeIfPresent(DraftKind.self, forKey: .kind) ?? .reply
        self.platformId = try c.decodeIfPresent(String.self, forKey: .platformId) ?? "generic"
        self.platformName = try c.decodeIfPresent(String.self, forKey: .platformName) ?? "Any Website"
        self.community = try c.decodeIfPresent(String.self, forKey: .community) ?? ""
        self.sourceURL = try c.decodeIfPresent(String.self, forKey: .sourceURL) ?? ""
        self.title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        self.body = try c.decodeIfPresent(String.self, forKey: .body) ?? ""
        self.alternates = try c.decodeIfPresent([DraftAlternate].self, forKey: .alternates) ?? []
        self.tones = try c.decodeIfPresent([String].self, forKey: .tones) ?? []
        self.personaId = try c.decodeIfPresent(String.self, forKey: .personaId) ?? "everyday-redditor"
        self.personaName = try c.decodeIfPresent(String.self, forKey: .personaName) ?? "Everyday Redditor"
        self.humanityScore = try c.decodeIfPresent(Int.self, forKey: .humanityScore) ?? 100
        self.createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        self.updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? self.createdAt
    }

    public var displayTitle: String {
        if !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return title
        }
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return "Untitled Draft" }
        let firstLine = trimmed.split(whereSeparator: \.isNewline).first.map(String.init) ?? trimmed
        return String(firstLine.prefix(80))
    }
}
