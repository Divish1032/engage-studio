import Foundation

public enum PageKind: String, Codable, Equatable, Sendable {
    case postDetail
    case commentPermalink
    case channelFeed
    case genericPage

    public var displayLabel: String {
        switch self {
        case .postDetail: return "Post Thread"
        case .commentPermalink: return "Focused Comment"
        case .channelFeed: return "Channel Feed"
        case .genericPage: return "Web Page"
        }
    }

    public var symbolName: String {
        switch self {
        case .postDetail: return "doc.text"
        case .commentPermalink: return "arrowshape.turn.up.left.circle"
        case .channelFeed: return "list.bullet.rectangle"
        case .genericPage: return "globe"
        }
    }
}

public struct CommentNode: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var parentId: String?
    public var author: String
    public var body: String
    public var depth: Int
    public var score: String
    public var timestamp: String
    public var isOP: Bool
    public var isFocused: Bool

    public init(
        id: String,
        parentId: String? = nil,
        author: String = "",
        body: String,
        depth: Int = 0,
        score: String = "",
        timestamp: String = "",
        isOP: Bool = false,
        isFocused: Bool = false
    ) {
        self.id = id
        self.parentId = parentId
        self.author = author
        self.body = body
        self.depth = depth
        self.score = score
        self.timestamp = timestamp
        self.isOP = isOP
        self.isFocused = isFocused
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        let rawParent = try c.decodeIfPresent(String.self, forKey: .parentId)
        self.parentId = (rawParent?.isEmpty == false) ? rawParent : nil
        self.author = try c.decodeIfPresent(String.self, forKey: .author) ?? ""
        self.body = try c.decodeIfPresent(String.self, forKey: .body) ?? ""
        self.depth = max(0, try c.decodeIfPresent(Int.self, forKey: .depth) ?? 0)
        self.score = try c.decodeIfPresent(String.self, forKey: .score) ?? ""
        self.timestamp = try c.decodeIfPresent(String.self, forKey: .timestamp) ?? ""
        self.isOP = try c.decodeIfPresent(Bool.self, forKey: .isOP) ?? false
        self.isFocused = try c.decodeIfPresent(Bool.self, forKey: .isFocused) ?? false
    }

    public var displayAuthor: String {
        author.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "commenter" : author
    }
}

public struct FeedPostPreview: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var title: String
    public var author: String
    public var flair: String
    public var score: String
    public var url: String

    public init(
        id: String = UUID().uuidString,
        title: String,
        author: String = "",
        flair: String = "",
        score: String = "",
        url: String = ""
    ) {
        self.id = id
        self.title = title
        self.author = author
        self.flair = flair
        self.score = score
        self.url = url
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        self.title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        self.author = try c.decodeIfPresent(String.self, forKey: .author) ?? ""
        self.flair = try c.decodeIfPresent(String.self, forKey: .flair) ?? ""
        self.score = try c.decodeIfPresent(String.self, forKey: .score) ?? ""
        self.url = try c.decodeIfPresent(String.self, forKey: .url) ?? ""
    }
}

public struct PageContext: Codable, Equatable, Sendable {
    public var url: String
    public var pageTitle: String
    public var pageKind: PageKind
    public var title: String
    public var body: String
    public var author: String
    public var community: String
    public var flair: String
    public var score: String
    public var linkURL: String
    public var communityDescription: String
    public var communityRules: [String]
    public var selectedText: String
    public var comments: [String]
    public var commentNodes: [CommentNode]
    public var focusedCommentId: String?
    public var feedPosts: [FeedPostPreview]
    public var isCommentView: Bool
    public var extractedAt: Date

    public static let empty = PageContext(
        url: "",
        pageTitle: "",
        pageKind: .genericPage,
        title: "",
        body: "",
        author: "",
        community: "",
        flair: "",
        score: "",
        linkURL: "",
        communityDescription: "",
        communityRules: [],
        selectedText: "",
        comments: [],
        commentNodes: [],
        focusedCommentId: nil,
        feedPosts: [],
        isCommentView: false,
        extractedAt: .distantPast
    )

    public init(
        url: String = "",
        pageTitle: String = "",
        pageKind: PageKind = .genericPage,
        title: String = "",
        body: String = "",
        author: String = "",
        community: String = "",
        flair: String = "",
        score: String = "",
        linkURL: String = "",
        communityDescription: String = "",
        communityRules: [String] = [],
        selectedText: String = "",
        comments: [String] = [],
        commentNodes: [CommentNode] = [],
        focusedCommentId: String? = nil,
        feedPosts: [FeedPostPreview] = [],
        isCommentView: Bool = false,
        extractedAt: Date = Date()
    ) {
        self.url = url
        self.pageTitle = pageTitle
        self.pageKind = pageKind
        self.title = title
        self.body = body
        self.author = author
        self.community = community
        self.flair = flair
        self.score = score
        self.linkURL = linkURL
        self.communityDescription = communityDescription
        self.communityRules = communityRules
        self.selectedText = selectedText
        self.comments = comments
        self.commentNodes = commentNodes
        self.focusedCommentId = focusedCommentId
        self.feedPosts = feedPosts
        self.isCommentView = isCommentView
        self.extractedAt = extractedAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.url = try c.decodeIfPresent(String.self, forKey: .url) ?? ""
        self.pageTitle = try c.decodeIfPresent(String.self, forKey: .pageTitle) ?? ""
        self.pageKind = try c.decodeIfPresent(PageKind.self, forKey: .pageKind) ?? .genericPage
        self.title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        self.body = try c.decodeIfPresent(String.self, forKey: .body) ?? ""
        self.author = try c.decodeIfPresent(String.self, forKey: .author) ?? ""
        self.community = try c.decodeIfPresent(String.self, forKey: .community) ?? ""
        self.flair = try c.decodeIfPresent(String.self, forKey: .flair) ?? ""
        self.score = try c.decodeIfPresent(String.self, forKey: .score) ?? ""
        self.linkURL = try c.decodeIfPresent(String.self, forKey: .linkURL) ?? ""
        self.communityDescription = try c.decodeIfPresent(String.self, forKey: .communityDescription) ?? ""
        self.communityRules = try c.decodeIfPresent([String].self, forKey: .communityRules) ?? []
        self.selectedText = try c.decodeIfPresent(String.self, forKey: .selectedText) ?? ""
        self.comments = try c.decodeIfPresent([String].self, forKey: .comments) ?? []
        self.commentNodes = try c.decodeIfPresent([CommentNode].self, forKey: .commentNodes) ?? []
        let rawFocused = try c.decodeIfPresent(String.self, forKey: .focusedCommentId)
        self.focusedCommentId = (rawFocused?.isEmpty == false) ? rawFocused : nil
        self.feedPosts = try c.decodeIfPresent([FeedPostPreview].self, forKey: .feedPosts) ?? []
        self.isCommentView = try c.decodeIfPresent(Bool.self, forKey: .isCommentView) ?? false
        self.extractedAt = try c.decodeIfPresent(Date.self, forKey: .extractedAt) ?? Date()
    }

    public var hasContent: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
        !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
        !selectedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
        !commentNodes.isEmpty ||
        !comments.isEmpty ||
        !feedPosts.isEmpty ||
        !communityDescription.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public func comment(id: String) -> CommentNode? {
        commentNodes.first(where: { $0.id == id })
    }

    /// Returns the ordered thread path from root comment down to `commentId`: `[root, ..., parent, target]`.
    public func ancestorChain(for commentId: String) -> [CommentNode] {
        let byId = Dictionary(uniqueKeysWithValues: commentNodes.map { ($0.id, $0) })
        guard var current = byId[commentId] else { return [] }
        var chain: [CommentNode] = [current]
        var visited: Set<String> = [current.id]

        while let pid = current.parentId, let parent = byId[pid], !visited.contains(pid) {
            chain.append(parent)
            visited.insert(pid)
            current = parent
        }
        return chain.reversed()
    }

    public func childReplies(of commentId: String) -> [CommentNode] {
        commentNodes.filter { $0.parentId == commentId }
    }

    public var formattedSummary: String {
        formattedReplyContext(targetCommentId: focusedCommentId)
    }

    public func formattedReplyContext(targetCommentId: String?) -> String {
        var parts: [String] = []
        var headerLines: [String] = []
        if !community.isEmpty { headerLines.append("Community: \(community)") }
        if !author.isEmpty { headerLines.append("Post Author (OP): \(author)") }
        if !flair.isEmpty { headerLines.append("Flair: \(flair)") }
        if !title.isEmpty { headerLines.append("Post Title: \(title)") }
        if !linkURL.isEmpty { headerLines.append("Shared Link: \(linkURL)") }
        if !url.isEmpty { headerLines.append("URL: \(url)") }
        if !headerLines.isEmpty {
            parts.append(headerLines.joined(separator: "\n"))
        }

        if !body.isEmpty {
            parts.append("ORIGINAL POST BODY:\n\(String(body.prefix(3800)))")
        }

        if let targetId = targetCommentId, !targetId.isEmpty {
            let chain = ancestorChain(for: targetId)
            if !chain.isEmpty {
                var threadLines: [String] = []
                for (index, node) in chain.enumerated() {
                    let isTarget = (index == chain.count - 1)
                    let opTag = node.isOP ? " [OP]" : ""
                    let scoreTag = node.score.isEmpty ? "" : " (\(node.score))"
                    let prefix: String
                    if isTarget {
                        prefix = ">>> TARGET COMMENT YOU ARE REPLYING TO (Depth \(node.depth) — \(node.displayAuthor)\(opTag)\(scoreTag)):"
                    } else if index == 0 {
                        prefix = "[Root Comment — \(node.displayAuthor)\(opTag)\(scoreTag)]:"
                    } else {
                        let indent = String(repeating: "  ", count: min(index, 4))
                        prefix = "\(indent)↳ [Reply Depth \(node.depth) — \(node.displayAuthor)\(opTag)\(scoreTag)]:"
                    }
                    threadLines.append("\(prefix)\n\(String(node.body.prefix(isTarget ? 1800 : 1000)))")
                }
                parts.append("SELECTED COMMENT THREAD (TOP-DOWN):\n" + threadLines.joined(separator: "\n\n"))

                let children = childReplies(of: targetId).prefix(2)
                if !children.isEmpty {
                    let childText = children.map { child in
                        "- \(child.displayAuthor)\(child.isOP ? " [OP]" : ""): \(String(child.body.prefix(350)))"
                    }.joined(separator: "\n")
                    parts.append("EXISTING REPLIES ALREADY UNDER TARGET COMMENT (avoid repeating them):\n\(childText)")
                }
            }
        } else if !selectedText.isEmpty {
            parts.append("HIGHLIGHTED / FOCUSED EXCERPT TO REPLY TO:\n\(String(selectedText.prefix(2500)))")
        } else if !commentNodes.isEmpty {
            let topLevel = commentNodes.filter { $0.depth == 0 }.prefix(5)
            let sample = (topLevel.isEmpty ? Array(commentNodes.prefix(5)) : Array(topLevel))
            let joined = sample.enumerated().map { idx, node in
                "[\(idx + 1)] \(node.displayAuthor)\(node.isOP ? " [OP]" : ""): \(String(node.body.prefix(500)))"
            }.joined(separator: "\n")
            parts.append("TOP COMMENTS ALREADY ON THIS POST (for context, do not duplicate them):\n\(joined)")
        } else if !comments.isEmpty {
            let joined = comments.prefix(5).enumerated().map { idx, text in
                "[\(idx + 1)] \(String(text.prefix(600)))"
            }.joined(separator: "\n")
            parts.append("NEARBY COMMENTS:\n\(joined)")
        }

        if targetCommentId != nil && !selectedText.isEmpty {
            parts.append("USER HIGHLIGHTED PHRASE:\n\(String(selectedText.prefix(800)))")
        }

        return parts.joined(separator: "\n\n")
    }

    public func formattedNewPostContext(
        basis: NewPostBasis,
        communityOverride: String,
        selectedFeedPost: FeedPostPreview?
    ) -> String {
        var parts: [String] = []
        let activeCommunity = communityOverride.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? community
            : communityOverride.trimmingCharacters(in: .whitespacesAndNewlines)

        if !activeCommunity.isEmpty {
            parts.append("Target Channel / Community: \(activeCommunity)")
        }
        if !communityDescription.isEmpty {
            parts.append("Channel Description & Vibe:\n\(String(communityDescription.prefix(1200)))")
        }
        if !communityRules.isEmpty {
            let rulesText = communityRules.prefix(8).enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n")
            parts.append("Channel Rules to Respect:\n\(rulesText)")
        }

        switch basis {
        case .channel:
            if !feedPosts.isEmpty {
                let sample = feedPosts.prefix(10).enumerated().map { idx, post in
                    let flairPart = post.flair.isEmpty ? "" : " [\(post.flair)]"
                    let scorePart = post.score.isEmpty ? "" : " (\(post.score))"
                    return "[\(idx + 1)] \(post.title)\(flairPart)\(scorePart)"
                }.joined(separator: "\n")
                parts.append("Recent Posts on This Channel (match the community register; write a fresh original post, do not copy these):\n\(sample)")
            } else if !title.isEmpty {
                parts.append("Current Page Context: \(title)")
            }
        case .post:
            if let feedPost = selectedFeedPost {
                parts.append("REFERENCE POST SELECTED FROM CHANNEL:\nTitle: \(feedPost.title)" +
                             (feedPost.author.isEmpty ? "" : "\nAuthor: \(feedPost.author)") +
                             (feedPost.flair.isEmpty ? "" : "\nFlair: \(feedPost.flair)") +
                             (feedPost.url.isEmpty ? "" : "\nURL: \(feedPost.url)"))
            } else {
                var postLines: [String] = []
                if !title.isEmpty { postLines.append("Title: \(title)") }
                if !author.isEmpty { postLines.append("Author: \(author)") }
                if !body.isEmpty { postLines.append("Body:\n\(String(body.prefix(3200)))") }
                if !postLines.isEmpty {
                    parts.append("OPEN POST / THREAD TO BUILD UPON OR RESPOND TO AS A NEW STANDALONE POST:\n" + postLines.joined(separator: "\n"))
                }
                if !commentNodes.isEmpty {
                    let themes = commentNodes.prefix(5).map { "- \($0.displayAuthor): \(String($0.body.prefix(320)))" }.joined(separator: "\n")
                    parts.append("Key Discussion Angles in the Comments:\n\(themes)")
                }
            }
        case .scratch:
            break
        }

        return parts.joined(separator: "\n\n")
    }
}
