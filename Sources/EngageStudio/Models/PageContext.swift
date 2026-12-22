import Foundation

public struct PageContext: Codable, Equatable, Sendable {
    public var url: String
    public var pageTitle: String
    public var title: String
    public var body: String
    public var author: String
    public var community: String
    public var selectedText: String
    public var comments: [String]
    public var isCommentView: Bool
    public var extractedAt: Date

    public static let empty = PageContext(
        url: "",
        pageTitle: "",
        title: "",
        body: "",
        author: "",
        community: "",
        selectedText: "",
        comments: [],
        isCommentView: false,
        extractedAt: .distantPast
    )

    public init(
        url: String = "",
        pageTitle: String = "",
        title: String = "",
        body: String = "",
        author: String = "",
        community: String = "",
        selectedText: String = "",
        comments: [String] = [],
        isCommentView: Bool = false,
        extractedAt: Date = Date()
    ) {
        self.url = url
        self.pageTitle = pageTitle
        self.title = title
        self.body = body
        self.author = author
        self.community = community
        self.selectedText = selectedText
        self.comments = comments
        self.isCommentView = isCommentView
        self.extractedAt = extractedAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.url = try c.decodeIfPresent(String.self, forKey: .url) ?? ""
        self.pageTitle = try c.decodeIfPresent(String.self, forKey: .pageTitle) ?? ""
        self.title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        self.body = try c.decodeIfPresent(String.self, forKey: .body) ?? ""
        self.author = try c.decodeIfPresent(String.self, forKey: .author) ?? ""
        self.community = try c.decodeIfPresent(String.self, forKey: .community) ?? ""
        self.selectedText = try c.decodeIfPresent(String.self, forKey: .selectedText) ?? ""
        self.comments = try c.decodeIfPresent([String].self, forKey: .comments) ?? []
        self.isCommentView = try c.decodeIfPresent(Bool.self, forKey: .isCommentView) ?? false
        self.extractedAt = try c.decodeIfPresent(Date.self, forKey: .extractedAt) ?? Date()
    }

    public var hasContent: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
        !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
        !selectedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
        !comments.isEmpty
    }

    public var formattedSummary: String {
        var parts: [String] = []
        if !community.isEmpty { parts.append("Community: \(community)") }
        if !author.isEmpty { parts.append("Author: \(author)") }
        if !title.isEmpty { parts.append("Title: \(title)") }
        if !url.isEmpty { parts.append("URL: \(url)") }
        if !selectedText.isEmpty {
            parts.append("Highlighted / Focused Comment:\n\(String(selectedText.prefix(2500)))")
        }
        if !body.isEmpty {
            parts.append("Post / Page Body:\n\(String(body.prefix(4500)))")
        }
        if !comments.isEmpty {
            let joined = comments.prefix(5).enumerated().map { idx, text in
                "[\(idx + 1)] \(String(text.prefix(800)))"
            }.joined(separator: "\n")
            parts.append("Nearby Comments:\n\(joined)")
        }
        return parts.joined(separator: "\n\n")
    }
}
