import XCTest
@testable import EngageStudio

final class ThreadExtractionTests: XCTestCase {
    func testAncestorChainResolvesNestedThreadAndGuardsCycles() {
        let root = CommentNode(id: "t1_root", parentId: nil, author: "alice", body: "Root point about harness design", depth: 0, score: "120 pts", isOP: false)
        let mid = CommentNode(id: "t1_mid", parentId: "t1_root", author: "bob", body: "OP reply clarifying repo structure", depth: 1, score: "45 pts", isOP: true)
        let leaf = CommentNode(id: "t1_leaf", parentId: "t1_mid", author: "charlie", body: "Do tests catch silent assertion weakening?", depth: 2, score: "18 pts", isOP: false)
        let child = CommentNode(id: "t1_child", parentId: "t1_leaf", author: "dana", body: "Checking raw diffs helps a lot.", depth: 3, score: "5 pts", isOP: false)

        let ctx = PageContext(
            url: "https://www.reddit.com/r/OpenAI/comments/abc/test/",
            pageKind: .postDetail,
            title: "Coding models feel identical once specs are tight",
            body: "Detailed post body about bounded tickets.",
            author: "bob",
            community: "r/OpenAI",
            commentNodes: [root, mid, leaf, child]
        )

        let chain = ctx.ancestorChain(for: "t1_leaf")
        XCTAssertEqual(chain.map(\.id), ["t1_root", "t1_mid", "t1_leaf"])
        XCTAssertEqual(ctx.childReplies(of: "t1_leaf").map(\.id), ["t1_child"])

        let replyContext = ctx.formattedReplyContext(targetCommentId: "t1_leaf")
        XCTAssertTrue(replyContext.contains("ORIGINAL POST BODY:"))
        XCTAssertTrue(replyContext.contains("[Root Comment — alice"))
        XCTAssertTrue(replyContext.contains("bob [OP]"))
        XCTAssertTrue(replyContext.contains(">>> TARGET COMMENT YOU ARE REPLYING TO"))
        XCTAssertTrue(replyContext.contains("EXISTING REPLIES ALREADY UNDER TARGET COMMENT"))

        // Cycle safety check
        let cyclicA = CommentNode(id: "a", parentId: "b", author: "u1", body: "A", depth: 1)
        let cyclicB = CommentNode(id: "b", parentId: "a", author: "u2", body: "B", depth: 2)
        let cyclicCtx = PageContext(commentNodes: [cyclicA, cyclicB])
        XCTAssertEqual(cyclicCtx.ancestorChain(for: "a").count, 2)
    }

    func testNewPostChannelAndPostInspirationPrompt() {
        let feedPost = FeedPostPreview(
            id: "p1",
            title: "Anyone else hitting diminishing returns on frontier reasoning?",
            author: "dev123",
            flair: "Discussion",
            score: "340 pts",
            url: "https://www.reddit.com/r/OpenAI/comments/xyz/"
        )
        let ctx = PageContext(
            url: "https://www.reddit.com/r/OpenAI/",
            pageKind: .channelFeed,
            community: "r/OpenAI",
            communityDescription: "A community for discussing OpenAI models, workflows, and engineering trade-offs.",
            communityRules: ["Keep discussions constructive", "No low-effort self-promo"],
            feedPosts: [feedPost]
        )

        let channelContext = ctx.formattedNewPostContext(
            basis: .channel,
            communityOverride: "r/OpenAI",
            selectedFeedPost: nil
        )
        XCTAssertTrue(channelContext.contains("Target Channel / Community: r/OpenAI"))
        XCTAssertTrue(channelContext.contains("Channel Rules to Respect:"))
        XCTAssertTrue(channelContext.contains("Anyone else hitting diminishing returns"))

        let postBasisContext = ctx.formattedNewPostContext(
            basis: .post,
            communityOverride: "r/OpenAI",
            selectedFeedPost: feedPost
        )
        XCTAssertTrue(postBasisContext.contains("REFERENCE POST SELECTED FROM CHANNEL:"))

        let request = GenerationRequest(
            kind: .newPost,
            platform: Platform.builtInPlatforms[0],
            context: ctx,
            manualContext: "",
            communityOverride: "r/OpenAI",
            newPostBasis: .channel,
            postTopic: "Why test harnesses matter more than raw model IQ",
            postFormat: .experience,
            persona: Persona.builtInPersonas[1],
            tones: ["Technical", "Direct"],
            steeringPrompt: "Focus on real CI loops",
            twoPassHumanize: true,
            scrubArtifacts: true,
            model: "gemini-4-neon-high",
            effortLevel: "high",
            agyPathOverride: ""
        )

        let prompt = DraftGenerator.buildDraftingPrompt(request: request)
        XCTAssertTrue(prompt.contains("CORE TOPIC TO WRITE ABOUT:"))
        XCTAssertTrue(prompt.contains("POST FORMAT (Experience):"))
        XCTAssertTrue(prompt.contains("Why test harnesses matter more than raw model IQ"))

        let topicPrompt = DraftGenerator.buildTopicSuggestionPrompt(
            platform: Platform.builtInPlatforms[0],
            context: ctx,
            basis: .channel,
            communityOverride: "r/OpenAI",
            selectedFeedPost: nil,
            steeringHint: "agent harnesses"
        )
        XCTAssertTrue(topicPrompt.contains("Suggest 5 concrete, original post topic ideas"))
        XCTAssertTrue(topicPrompt.contains("agent harnesses"))
    }

    func testLegacyPageContextJSONDecodesCleanly() throws {
        let legacyJSON = """
        {
          "url": "https://example.com/post",
          "pageTitle": "Example",
          "title": "Hello",
          "body": "Body text",
          "author": "alice",
          "community": "example.com",
          "selectedText": "",
          "comments": ["bob: nice"],
          "isCommentView": false
        }
        """
        let decoded = try JSONDecoder().decode(PageContext.self, from: Data(legacyJSON.utf8))
        XCTAssertEqual(decoded.pageKind, .genericPage)
        XCTAssertEqual(decoded.title, "Hello")
        XCTAssertEqual(decoded.comments, ["bob: nice"])
        XCTAssertTrue(decoded.commentNodes.isEmpty)
        XCTAssertTrue(decoded.feedPosts.isEmpty)
    }
}
