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

    public static func jsonSchema(includeTitle: Bool) -> String {
        if includeTitle {
            return #"{"type":"object","properties":{"variants":{"type":"array","minItems":3,"maxItems":3,"items":{"type":"object","properties":{"label":{"type":"string"},"title":{"type":"string"},"body":{"type":"string"}},"required":["label","title","body"],"additionalProperties":false}}},"required":["variants"],"additionalProperties":false}"#
        }
        return #"{"type":"object","properties":{"variants":{"type":"array","minItems":3,"maxItems":3,"items":{"type":"object","properties":{"label":{"type":"string"},"body":{"type":"string"}},"required":["label","body"],"additionalProperties":false}}},"required":["variants"],"additionalProperties":false}"#
    }

    public static func buildDraftingPrompt(request: GenerationRequest) -> String {
        let contextText: String = {
            let manual = request.manualContext.trimmingCharacters(in: .whitespacesAndNewlines)
            if !manual.isEmpty {
                return manual
            }
            let extracted = request.context.formattedSummary
            return extracted.isEmpty ? "(No page context extracted.)" : extracted
        }()

        let community = request.communityOverride.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? request.context.community
            : request.communityOverride.trimmingCharacters(in: .whitespacesAndNewlines)

        let toneLine = request.tones.isEmpty ? "Natural, grounded" : request.tones.joined(separator: ", ")
        let steering = request.steeringPrompt.trimmingCharacters(in: .whitespacesAndNewlines)

        let taskLine: String
        let shapeLine: String
        if request.kind == .newPost {
            taskLine = "Write 3 distinct options for a NEW POST on \(request.platform.name)" + (community.isEmpty ? "." : " in \(community).")
            shapeLine = "Each variant must include a realistic `title` and `body`."
        } else {
            taskLine = "Write 3 distinct options for a REPLY on \(request.platform.name)" + (community.isEmpty ? "." : " in \(community).")
            shapeLine = "Each variant must include only `label` and `body` (no title)."
        }

        return """
        Do not call any tools, do not inspect files, do not run commands. Respond strictly with the requested JSON object.

        TASK:
        \(taskLine)
        Produce exactly 3 variants labeled: "Direct", "Conversational", and "Punchy".
        \(shapeLine)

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

        // Try decoding directly from response string (handles JSON-in-text or markdown fences).
        if let extractedData = extractJSONObject(from: response.response),
           let parsed = decodePayload(extractedData),
           !parsed.isEmpty {
            return parsed
        }

        // Plain text fallback so a valid generation isn't lost if a model ignores schema.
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
