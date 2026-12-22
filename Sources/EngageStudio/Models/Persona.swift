import Foundation

public struct Persona: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let summary: String
    public let voiceInstructions: String

    public static let builtInPersonas: [Persona] = [
        Persona(
            id: "everyday-redditor",
            name: "Everyday Redditor",
            summary: "Relaxed peer voice, natural phrasing, zero polish.",
            voiceInstructions: """
            Sound like a real everyday person replying between tasks. Short natural paragraphs, casual contractions, direct reaction to a specific point. Skip formal capitalization when it fits a casual thread (especially Reddit), never lecture, never summarize the thread back to them.
            """
        ),
        Persona(
            id: "dry-tech-insider",
            name: "Dry Tech Insider",
            summary: "Pragmatic engineer, understated wit, trade-off focused.",
            voiceInstructions: """
            Sound like a senior engineer who has shipped and debugged real systems for years. Dry, understated, allergic to hype. Focus on concrete trade-offs, operational reality, and specific details instead of abstractions or cheerleading.
            """
        ),
        Persona(
            id: "punchy-storyteller",
            name: "Punchy Storyteller",
            summary: "Sharp concrete hook, crisp rhythm, memorable analogy.",
            voiceInstructions: """
            Open with a grounded moment, observation, or sharp everyday analogy rather than throat-clearing. Keep sentences varied in length and punchy without sounding like LinkedIn broetry or clickbait. Leave one strong point ringing clearly.
            """
        )
    ]

    public static let availableTones: [String] = [
        "Casual",
        "Curious",
        "Direct",
        "Empathetic",
        "Punchy",
        "Storytelling",
        "Supportive",
        "Technical",
        "Witty"
    ]

    public static func find(id: String) -> Persona {
        builtInPersonas.first(where: { $0.id == id }) ?? builtInPersonas[0]
    }
}
