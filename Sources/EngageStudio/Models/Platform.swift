import Foundation

public enum ExtractorKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case reddit
    case hackerNews
    case xTwitter
    case linkedIn
    case github
    case genericWeb

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .reddit: return "Reddit"
        case .hackerNews: return "Hacker News"
        case .xTwitter: return "X / Twitter"
        case .linkedIn: return "LinkedIn"
        case .github: return "GitHub"
        case .genericWeb: return "Generic Web"
        }
    }
}

public struct PlatformSelectors: Codable, Equatable, Sendable {
    public var authorSelector: String
    public var bodySelector: String
    public var commentSelector: String
    public var replyInputSelector: String
    public var titleSelector: String

    public static let defaultValue = PlatformSelectors(
        authorSelector: "[class*='author'], [rel='author']",
        bodySelector: "article, main, [role='main']",
        commentSelector: "[class*='comment'], [data-testid*='comment']",
        replyInputSelector: "textarea, [contenteditable='true'][role='textbox']",
        titleSelector: "h1, article h1, meta[property='og:title']"
    )

    public init(
        authorSelector: String,
        bodySelector: String,
        commentSelector: String,
        replyInputSelector: String,
        titleSelector: String
    ) {
        self.authorSelector = authorSelector
        self.bodySelector = bodySelector
        self.commentSelector = commentSelector
        self.replyInputSelector = replyInputSelector
        self.titleSelector = titleSelector
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Self.defaultValue
        self.authorSelector = try c.decodeIfPresent(String.self, forKey: .authorSelector) ?? d.authorSelector
        self.bodySelector = try c.decodeIfPresent(String.self, forKey: .bodySelector) ?? d.bodySelector
        self.commentSelector = try c.decodeIfPresent(String.self, forKey: .commentSelector) ?? d.commentSelector
        self.replyInputSelector = try c.decodeIfPresent(String.self, forKey: .replyInputSelector) ?? d.replyInputSelector
        self.titleSelector = try c.decodeIfPresent(String.self, forKey: .titleSelector) ?? d.titleSelector
    }
}

public struct Platform: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var symbolName: String
    public var accentHex: String
    public var homeURL: String
    public var hostPatterns: [String]
    public var extractorKind: ExtractorKind
    public var isBuiltIn: Bool
    public var isEnabled: Bool
    public var writingGuidelines: String
    public var customSelectors: PlatformSelectors
    public var customExtractorJS: String

    public init(
        id: String,
        name: String,
        symbolName: String,
        accentHex: String,
        homeURL: String,
        hostPatterns: [String],
        extractorKind: ExtractorKind,
        isBuiltIn: Bool,
        isEnabled: Bool,
        writingGuidelines: String,
        customSelectors: PlatformSelectors = .defaultValue,
        customExtractorJS: String = ""
    ) {
        self.id = id
        self.name = name
        self.symbolName = symbolName
        self.accentHex = accentHex
        self.homeURL = homeURL
        self.hostPatterns = hostPatterns
        self.extractorKind = extractorKind
        self.isBuiltIn = isBuiltIn
        self.isEnabled = isEnabled
        self.writingGuidelines = writingGuidelines
        self.customSelectors = customSelectors
        self.customExtractorJS = customExtractorJS
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.name = try c.decode(String.self, forKey: .name)
        self.symbolName = try c.decodeIfPresent(String.self, forKey: .symbolName) ?? "globe"
        self.accentHex = try c.decodeIfPresent(String.self, forKey: .accentHex) ?? "#64748B"
        self.homeURL = try c.decodeIfPresent(String.self, forKey: .homeURL) ?? "https://www.google.com"
        self.hostPatterns = try c.decodeIfPresent([String].self, forKey: .hostPatterns) ?? []
        self.extractorKind = try c.decodeIfPresent(ExtractorKind.self, forKey: .extractorKind) ?? .genericWeb
        self.isBuiltIn = try c.decodeIfPresent(Bool.self, forKey: .isBuiltIn) ?? false
        self.isEnabled = try c.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
        self.writingGuidelines = try c.decodeIfPresent(String.self, forKey: .writingGuidelines) ?? ""
        self.customSelectors = try c.decodeIfPresent(PlatformSelectors.self, forKey: .customSelectors) ?? .defaultValue
        self.customExtractorJS = try c.decodeIfPresent(String.self, forKey: .customExtractorJS) ?? ""
    }

    public func matches(url: URL) -> Bool {
        guard let host = url.host?.lowercased(), !hostPatterns.isEmpty else {
            return false
        }
        return hostPatterns.contains { raw in
            let pattern = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !pattern.isEmpty else { return false }
            return host == pattern || host.hasSuffix("." + pattern)
        }
    }

    public static let builtInPlatforms: [Platform] = [
        Platform(
            id: "reddit",
            name: "Reddit",
            symbolName: "bubble.left.and.bubble.right.fill",
            accentHex: "#FF4500",
            homeURL: "https://www.reddit.com",
            hostPatterns: ["reddit.com", "old.reddit.com", "redd.it"],
            extractorKind: .reddit,
            isBuiltIn: true,
            isEnabled: true,
            writingGuidelines: """
            Write like a genuine Redditor who actually read the thread.
            - Jump straight into your reaction to a specific detail from the post or parent comment.
            - Short conversational paragraphs, never an essay or newsletter.
            - Redditors spot corporate polish and lecturing immediately; sound like a peer, not a brand or tutor.
            - For new posts, titles should read like a real person asking or sharing something concrete, not clickbait or a blog headline.
            """
        ),
        Platform(
            id: "hackernews",
            name: "Hacker News",
            symbolName: "chevron.left.forwardslash.chevron.right",
            accentHex: "#FF6600",
            homeURL: "https://news.ycombinator.com",
            hostPatterns: ["news.ycombinator.com"],
            extractorKind: .hackerNews,
            isBuiltIn: true,
            isEnabled: true,
            writingGuidelines: """
            Write like an experienced practitioner on Hacker News.
            - Be concise, grounded in concrete trade-offs or first-hand technical/operational experience.
            - Skip hype, buzzwords, and cheerleading; make one clear point cleanly.
            - Acknowledge nuance only through specific examples, never generic hedging.
            """
        ),
        Platform(
            id: "x",
            name: "X / Twitter",
            symbolName: "at",
            accentHex: "#1DA1F2",
            homeURL: "https://x.com",
            hostPatterns: ["x.com", "twitter.com"],
            extractorKind: .xTwitter,
            isBuiltIn: true,
            isEnabled: true,
            writingGuidelines: """
            Write a crisp, high-signal X/Twitter post or reply.
            - Tight pacing, zero throat-clearing, natural conversational rhythm.
            - Keep standard replies under 260 characters unless a short thread is requested.
            - Never use hashtags unless explicitly asked; avoid engagement-bait questions at the end.
            """
        ),
        Platform(
            id: "linkedin",
            name: "LinkedIn",
            symbolName: "briefcase.fill",
            accentHex: "#0A66C2",
            homeURL: "https://www.linkedin.com",
            hostPatterns: ["linkedin.com"],
            extractorKind: .linkedIn,
            isBuiltIn: true,
            isEnabled: true,
            writingGuidelines: """
            Write like a real person talking to peers on LinkedIn - strictly NO corporate fluff or "broetry".
            - Never do one-sentence-per-line dramatic hooks, emoji bullet lists, or "Agree? Thoughts?" closers.
            - Share a grounded observation or practical lesson in plain everyday language.
            """
        ),
        Platform(
            id: "github",
            name: "GitHub",
            symbolName: "curlybraces",
            accentHex: "#8B949E",
            homeURL: "https://github.com",
            hostPatterns: ["github.com"],
            extractorKind: .github,
            isBuiltIn: true,
            isEnabled: true,
            writingGuidelines: """
            Write like a thoughtful open-source contributor on GitHub Issues/Discussions.
            - Direct, constructive, specific to the repro/design trade-off being discussed.
            - Keep formatting clean and minimal; avoid filler compliments.
            """
        ),
        Platform(
            id: "generic",
            name: "Any Website",
            symbolName: "globe",
            accentHex: "#64748B",
            homeURL: "https://www.google.com",
            hostPatterns: [],
            extractorKind: .genericWeb,
            isBuiltIn: true,
            isEnabled: true,
            writingGuidelines: """
            Match the natural register of the community on this page.
            - Respond directly to the specific substance on the page in plain, natural human prose.
            """
        )
    ]
}
