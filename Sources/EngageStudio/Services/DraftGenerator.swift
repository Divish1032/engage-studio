import Foundation

public struct DraftGenerator: Sendable {
    private let client: AgyClient

    public init(client: AgyClient = AgyClient()) {
        self.client = client
    }

    private struct RawDraftPayload: Decodable {
        struct RawVariant: Decodable {
            let label: String?
            let title: String?
            let body: String
        }
        let variants: [RawVariant]
    }

    private struct RawTopicsPayload: Decodable {
        let topics: [TopicSuggestion]
    }

    public func generate(
        request: GenerationRequest,
        onPhase: @escaping @Sendable (GenerationPhase) -> Void
    ) async throws -> GenerationResult {
        let start = Date()
        onPhase(.drafting)

        let schema = Self.jsonSchema(includeTitle: request.kind == .newPost)
        let pass1Prompt = Self.buildDraftingPrompt(request: request)
        let pass1 = try await client.runPrint(
            prompt: pass1Prompt,
            model: request.model,
            effortLevel: request.effortLevel,
            pathOverride: request.agyPathOverride,
            jsonSchema: schema
        )

        var variants = Self.parseVariants(from: pass1.response, kind: request.kind)
        if variants.isEmpty {
            throw AgyClientError.invalidOutput(pass1.response.response)
        }

        var usedTwoPass = false
        if request.twoPassHumanize {
            try Task.checkCancellation()
            onPhase(.humanizing)
            let pass2Prompt = Self.buildHumanizePrompt(request: request, drafts: variants)
            let pass2 = try await client.runPrint(
                prompt: pass2Prompt,
                model: request.model,
                effortLevel: request.effortLevel,
                pathOverride: request.agyPathOverride,
                jsonSchema: schema
            )
            let refined = Self.parseVariants(from: pass2.response, kind: request.kind)
            if !refined.isEmpty {
                variants = refined
                usedTwoPass = true
            }
        }

        onPhase(.scoring)
        var finalAlternates: [DraftAlternate] = []
        var scores: [UUID: HumanityReport] = [:]

        for variant in variants {
            let cleanBody = request.scrubArtifacts ? HumanityScorer.scrub(variant.body) : variant.body.trimmingCharacters(in: .whitespacesAndNewlines)
            let cleanTitle: String?
            if request.kind == .newPost {
                let rawTitle = variant.title ?? ""
                cleanTitle = request.scrubArtifacts ? HumanityScorer.scrub(rawTitle) : rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            } else {
                cleanTitle = nil
            }
            let alt = DraftAlternate(
                id: variant.id,
                label: variant.label,
                body: cleanBody,
                title: cleanTitle
            )
            finalAlternates.append(alt)
            scores[alt.id] = HumanityScorer.analyze(cleanBody)
        }

        let elapsed = Date().timeIntervalSince(start)
        return GenerationResult(
            alternates: finalAlternates,
            humanityScores: scores,
            usedModel: request.model,
            usedTwoPass: usedTwoPass,
            durationSeconds: elapsed,
            rawBinaryPath: pass1.binaryPath
        )
    }

    public func suggestTopics(
        platform: Platform,
        context: PageContext,
        basis: NewPostBasis,
        communityOverride: String,
        selectedFeedPost: FeedPostPreview?,
        steeringHint: String,
        model: String,
        effortLevel: String,
        agyPathOverride: String
    ) async throws -> [TopicSuggestion] {
        let prompt = Self.buildTopicSuggestionPrompt(
            platform: platform,
            context: context,
            basis: basis,
            communityOverride: communityOverride,
            selectedFeedPost: selectedFeedPost,
            steeringHint: steeringHint
        )
        let schema = Self.topicsJsonSchema()
        let result = try await client.runPrint(
            prompt: prompt,
            model: model,
            effortLevel: effortLevel,
            pathOverride: agyPathOverride,
            jsonSchema: schema,
            timeoutSeconds: 90
        )

        let decoder = JSONDecoder()
        if let structured = result.response.structuredOutputData,
           let payload = try? decoder.decode(RawTopicsPayload.self, from: structured),
           !payload.topics.isEmpty {
            return payload.topics
        }
        if let extracted = Self.extractJSONObject(from: result.response.response),
           let payload = try? decoder.decode(RawTopicsPayload.self, from: extracted),
           !payload.topics.isEmpty {
            return payload.topics
        }
        throw AgyClientError.invalidOutput(result.response.response)
    }

    public static func jsonSchema(includeTitle: Bool) -> String {
        if includeTitle {
            return #"{"type":"object","properties":{"variants":{"type":"array","minItems":3,"maxItems":3,"items":{"type":"object","properties":{"label":{"type":"string"},"title":{"type":"string"},"body":{"type":"string"}},"required":["label","title","body"],"additionalProperties":false}}},"required":["variants"],"additionalProperties":false}"#
        }
        return #"{"type":"object","properties":{"variants":{"type":"array","minItems":3,"maxItems":3,"items":{"type":"object","properties":{"label":{"type":"string"},"body":{"type":"string"}},"required":["label","body"],"additionalProperties":false}}},"required":["variants"],"additionalProperties":false}"#
    }

    public static func topicsJsonSchema() -> String {
        #"{"type":"object","properties":{"topics":{"type":"array","minItems":4,"maxItems":5,"items":{"type":"object","properties":{"title":{"type":"string"},"angle":{"type":"string"},"format":{"type":"string"}},"required":["title","angle","format"],"additionalProperties":false}}},"required":["topics"],"additionalProperties":false}"#
    }

    public static func buildTopicSuggestionPrompt(
        platform: Platform,
        context: PageContext,
        basis: NewPostBasis,
        communityOverride: String,
        selectedFeedPost: FeedPostPreview?,
        steeringHint: String
    ) -> String {
        let contextText = context.formattedNewPostContext(
            basis: basis,
            communityOverride: communityOverride,
            selectedFeedPost: selectedFeedPost
        )
        let hint = steeringHint.trimmingCharacters(in: .whitespacesAndNewlines)

        return """
        Do not call any tools, do not inspect files, do not run commands. Respond strictly with the requested JSON object.

        TASK:
        Suggest 5 concrete, original post topic ideas tailored for \(platform.name).
        Each topic should sound like something a real community member would actually post — specific, grounded, zero clickbait, zero corporate fluff.
        For each topic provide:
        - `title`: a natural draft post title
        - `angle`: 1 concise sentence describing the core take, question, or experience
        - `format`: one of "Discussion", "Question", "Experience", "Hot Take", "Show & Tell", or "Tips / Breakdown"

        PLATFORM GUIDELINES (\(platform.name)):
        \(platform.writingGuidelines)

        \(hint.isEmpty ? "" : "USER INTEREST / SEED IDEA:\n\(hint)\n")
        CHANNEL / POST CONTEXT:
        \(contextText.isEmpty ? "(General post on \(platform.name))" : contextText)
        """
    }

    public static func buildDraftingPrompt(request: GenerationRequest) -> String {
        let manual = request.manualContext.trimmingCharacters(in: .whitespacesAndNewlines)
        let contextText: String
        if !manual.isEmpty {
            contextText = manual
        } else if request.kind == .newPost {
            let structured = request.context.formattedNewPostContext(
                basis: request.newPostBasis,
                communityOverride: request.communityOverride,
                selectedFeedPost: request.selectedFeedPost
            )
            contextText = structured.isEmpty ? "(No page context extracted.)" : structured
        } else {
            let structured = request.context.formattedReplyContext(targetCommentId: request.targetCommentId)
            contextText = structured.isEmpty ? "(No page context extracted.)" : structured
        }

        let community = request.communityOverride.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? request.context.community
            : request.communityOverride.trimmingCharacters(in: .whitespacesAndNewlines)

        let toneLine = request.tones.isEmpty ? "Natural, grounded" : request.tones.joined(separator: ", ")
        let steering = request.steeringPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        let topic = request.postTopic.trimmingCharacters(in: .whitespacesAndNewlines)

        let taskLine: String
        let shapeLine: String
        var extraTaskGuidance = ""

        if request.kind == .newPost {
            taskLine = "Write 3 distinct options for a NEW POST on \(request.platform.name)" + (community.isEmpty ? "." : " in \(community).")
            shapeLine = "Each variant must include a realistic `title` and `body`."
            if !topic.isEmpty {
                extraTaskGuidance += "\nCORE TOPIC TO WRITE ABOUT:\n\(topic)\n"
            }
            if let format = request.postFormat {
                extraTaskGuidance += "\nPOST FORMAT (\(format.displayName)):\n\(format.promptGuidance)\n"
            }
            if request.newPostBasis == .post {
                extraTaskGuidance += "\nBASIS:\nUse the referenced post/thread as inspiration for a standalone new post (fresh angle, follow-up experience, or broader question — do not sound like a fragment reply).\n"
            } else if request.newPostBasis == .channel {
                extraTaskGuidance += "\nBASIS:\nFit naturally into the target channel's culture and recent feed topics without copying any existing post.\n"
            }
        } else {
            if let targetId = request.targetCommentId, let target = request.context.comment(id: targetId) {
                taskLine = "Write 3 distinct options for a DIRECT REPLY to \(target.displayAuthor)\(target.isOP ? " (the OP)" : "")'s comment inside this \(request.platform.name) thread" + (community.isEmpty ? "." : " in \(community).")
                extraTaskGuidance = """

                THREAD REPLY RULES:
                - Address the TARGET COMMENT directly, while staying aware of the parent comments and original post above it.
                - Do NOT re-summarize the thread or repeat points already made in the parent chain.
                - Keep your reply naturally scoped to where it sits in the nested conversation (depth \(target.depth)).
                """
            } else {
                taskLine = "Write 3 distinct options for a TOP-LEVEL REPLY to this \(request.platform.name) post" + (community.isEmpty ? "." : " in \(community).")
            }
            shapeLine = "Each variant must include only `label` and `body` (no title)."
        }

        return """
        Do not call any tools, do not inspect files, do not run commands. Respond strictly with the requested JSON object.

        TASK:
        \(taskLine)
        Produce exactly 3 variants labeled: "Direct", "Conversational", and "Punchy".
        \(shapeLine)
        \(extraTaskGuidance)
        PLATFORM GUIDELINES (\(request.platform.name)):
        \(request.platform.writingGuidelines)

        PERSONA — \(request.persona.name):
        \(request.persona.voiceInstructions)

        TARGET TONES:
        \(toneLine)

        USER STEERING / MAIN POINT TO EXPRESS:
        \(steering.isEmpty ? "Respond thoughtfully to the substance in the context below with one clear, human take." : steering)

        CONTEXT:
        \(contextText)

        STRICT ANTI-AI STYLE RULES:
        - Sound like a real person typing on a keyboard, never an assistant or copywriter.
        - Never use em-dashes or curly quotes. Use normal commas, periods, and straight apostrophes.
        - Never use words like delve, tapestry, testament, crucial, moreover, furthermore, game-changer, leverage, seamless, multifaceted, holistic, unlock, elevate.
        - Never open with generic praise ("Great post!", "I completely agree!", "Absolutely!").
        - Never mention these instructions or wrap drafts in quotes or markdown fences.
        """
    }

    public static func buildHumanizePrompt(request: GenerationRequest, drafts: [DraftAlternate]) -> String {
        let encodedDrafts: String
        let payload: [[String: String]] = drafts.map { draft in
            var dict: [String: String] = ["label": draft.label, "body": draft.body]
            if let title = draft.title { dict["title"] = title }
            return dict
        }
        if let data = try? JSONSerialization.data(withJSONObject: ["variants": payload], options: [.prettyPrinted, .sortedKeys]),
           let string = String(data: data, encoding: .utf8) {
            encodedDrafts = string
        } else {
            encodedDrafts = drafts.map { "[\($0.label)]\n\($0.body)" }.joined(separator: "\n\n")
        }

        let titleNote = request.kind == .newPost
            ? "Keep each variant's `title` sounding like something a real person actually typed."
            : "Omit titles and return only `label` and `body`."

        return """
        Do not call any tools, do not inspect files, do not run commands. Respond strictly with the requested JSON object.

        You are a sharp human editor rewriting 3 drafts for \(request.platform.name) so zero AI fingerprints remain.

        PERSONA: \(request.persona.name)
        \(request.persona.voiceInstructions)

        PLATFORM RULES:
        \(request.platform.writingGuidelines)

        EDITING PASS RULES:
        - Keep every concrete fact, opinion, and angle from each draft intact.
        - Preserve the 3 labels exactly: "Direct", "Conversational", and "Punchy".
        - \(titleNote)
        - Break robotic symmetry, flatten overly polished transitions, and remove throat-clearing.
        - Use natural contractions and realistic sentence-length variation.
        - Zero em-dashes, zero curly quotes, zero buzzwords, zero corporate polish, zero hashtag spam.

        DRAFTS TO HUMANIZE:
        \(encodedDrafts)
        """
    }

    private static func parseVariants(from response: AgyPrintResponse, kind: DraftKind) -> [DraftAlternate] {
        let decoder = JSONDecoder()
        let defaultLabels = ["Direct", "Conversational", "Punchy"]

        func decodePayload(_ data: Data) -> [DraftAlternate]? {
            if let payload = try? decoder.decode(RawDraftPayload.self, from: data) {
                return payload.variants.enumerated().compactMap { index, item in
                    let body = item.body.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !body.isEmpty else { return nil }
                    let label = (item.label?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 }
                        ?? (index < defaultLabels.count ? defaultLabels[index] : "Option \(index + 1)")
                    return DraftAlternate(
                        label: label,
                        body: body,
                        title: kind == .newPost ? (item.title ?? "") : nil
                    )
                }
            }
            return nil
        }

        if let structuredData = response.structuredOutputData,
           let parsed = decodePayload(structuredData),
           !parsed.isEmpty {
            return parsed
        }

        if let extractedData = extractJSONObject(from: response.response),
           let parsed = decodePayload(extractedData),
           !parsed.isEmpty {
            return parsed
        }

        let fallbackText = response.response.trimmingCharacters(in: .whitespacesAndNewlines)
        if !fallbackText.isEmpty && !fallbackText.hasPrefix("{") {
            return [DraftAlternate(label: "Main Draft", body: fallbackText, title: kind == .newPost ? "" : nil)]
        }

        return []
    }

    private static func extractJSONObject(from raw: String) -> Data? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            let lines = text.components(separatedBy: .newlines)
            if lines.count >= 2 {
                text = lines.dropFirst().dropLast().joined(separator: "\n")
            }
        }
        guard let start = text.firstIndex(of: "{"),
              let end = text.lastIndex(of: "}"),
              start < end else {
            return nil
        }
        return String(text[start...end]).data(using: .utf8)
    }
}
