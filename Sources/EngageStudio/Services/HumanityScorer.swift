import Foundation

public enum HumanityScorer {
    private static let aiVocabulary: [(phrase: String, penalty: Int, label: String)] = [
        ("delve", 12, "Uses \"delve\""),
        ("tapestry", 14, "Uses \"tapestry\""),
        ("testament to", 12, "Uses \"testament to\""),
        ("game-changer", 10, "Uses \"game-changer\""),
        ("game changer", 10, "Uses \"game changer\""),
        ("it's important to note", 12, "Filler \"it's important to note\""),
        ("it is important to note", 12, "Filler \"it is important to note\""),
        ("in today's fast-paced", 14, "Cliché \"in today's fast-paced\""),
        ("let's dive in", 12, "Uses \"let's dive in\""),
        ("worth noting", 8, "Uses \"worth noting\""),
        ("at its core", 8, "Uses \"at its core\""),
        ("furthermore", 8, "Formal transition \"furthermore\""),
        ("moreover", 8, "Formal transition \"moreover\""),
        ("additionally,", 6, "Formal transition \"additionally\""),
        ("multifaceted", 12, "Uses \"multifaceted\""),
        ("holistic", 10, "Uses \"holistic\""),
        ("synergy", 12, "Corporate buzzword \"synergy\""),
        ("seamless", 7, "Uses \"seamless\""),
        ("leverage ", 7, "Uses \"leverage\""),
        ("unlock the", 9, "Uses \"unlock the\""),
        ("elevate your", 10, "Uses \"elevate your\""),
        ("hope this helps", 8, "Assistant sign-off \"hope this helps\""),
        ("rest assured", 10, "Uses \"rest assured\""),
        ("in conclusion", 10, "Essay closer \"in conclusion\""),
        ("navigate the complexities", 14, "Cliché \"navigate the complexities\"")
    ]

    private static let roboticOpeners: [(prefix: String, penalty: Int, label: String)] = [
        ("great post!", 12, "Generic opener \"Great post!\""),
        ("great question!", 12, "Generic opener \"Great question!\""),
        ("certainly!", 12, "Assistant opener \"Certainly!\""),
        ("absolutely!", 8, "Over-eager opener \"Absolutely!\""),
        ("i completely agree", 6, "Stock agreement opener"),
        ("as an ai", 35, "Self-identifies as AI"),
        ("here's a draft", 25, "Contains meta-chatter \"Here's a draft\""),
        ("sure, here", 25, "Contains meta-chatter \"Sure, here\"")
    ]

    public static func scrub(_ input: String) -> String {
        var text = input

        // Strip invisible Unicode artifacts.
        let invisibleScalars: Set<UnicodeScalar> = [
            "\u{200B}", "\u{200C}", "\u{200D}", "\u{2060}", "\u{FEFF}"
        ]
        text = String(text.unicodeScalars.filter { !invisibleScalars.contains($0) })
        text = text.replacingOccurrences(of: "\u{00A0}", with: " ")

        // Strip wrapping markdown code fences if accidentally emitted.
        let trimmedInitial = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedInitial.hasPrefix("```") && trimmedInitial.hasSuffix("```") {
            let lines = trimmedInitial.components(separatedBy: .newlines)
            if lines.count >= 2 {
                text = lines.dropFirst().dropLast().joined(separator: "\n")
            }
        }

        // Normalize smart punctuation to natural ASCII keyboard output.
        text = text
            .replacingOccurrences(of: "\u{201C}", with: "\"")
            .replacingOccurrences(of: "\u{201D}", with: "\"")
            .replacingOccurrences(of: "\u{2018}", with: "'")
            .replacingOccurrences(of: "\u{2019}", with: "'")
            .replacingOccurrences(of: "\u{2026}", with: "...")

        // Replace spaced and unspaced em/en dashes.
        text = text.replacingOccurrences(of: " — ", with: ", ")
        text = text.replacingOccurrences(of: "—", with: ", ")
        text = text.replacingOccurrences(of: " – ", with: " - ")
        text = text.replacingOccurrences(of: "–", with: "-")

        // Remove common AI meta preambles.
        let preambles = [
            #"^(sure|certainly|here(?:'s| is))\b[^\n:]*:\s*\n+"#,
            #"^draft:\s*\n*"#
        ]
        for pattern in preambles {
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) {
                let range = NSRange(text.startIndex..<text.endIndex, in: text)
                text = regex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: "")
            }
        }

        // Normalize whitespace per line and collapse 3+ blank lines.
        let normalizedLines = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .components(separatedBy: "\n")
            .map { line -> String in
                var cleaned = line.replacingOccurrences(of: "  ,", with: ",")
                cleaned = cleaned.replacingOccurrences(of: " , ", with: ", ")
                while cleaned.hasSuffix(" ") || cleaned.hasSuffix("\t") {
                    cleaned.removeLast()
                }
                return cleaned
            }
            .joined(separator: "\n")

        if let blankRegex = try? NSRegularExpression(pattern: #"\n{3,}"#, options: []) {
            let range = NSRange(normalizedLines.startIndex..<normalizedLines.endIndex, in: normalizedLines)
            text = blankRegex.stringByReplacingMatches(in: normalizedLines, options: [], range: range, withTemplate: "\n\n")
        } else {
            text = normalizedLines
        }

        text = text.trimmingCharacters(in: .whitespacesAndNewlines)

        // Strip wrapping outer quotes if the entire draft was quoted.
        if text.count >= 2 && text.hasPrefix("\"") && text.hasSuffix("\"") {
            let inner = String(text.dropFirst().dropLast())
            if !inner.contains("\"") {
                text = inner.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }

        return text
    }

    public static func analyze(_ input: String) -> HumanityReport {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            return HumanityReport(score: 0, flags: ["Empty draft"])
        }

        let lower = text.lowercased()
        var score = 100
        var flags: [String] = []

        for entry in roboticOpeners where lower.hasPrefix(entry.prefix) {
            score -= entry.penalty
            flags.append(entry.label)
        }

        for entry in aiVocabulary where lower.contains(entry.phrase) {
            score -= entry.penalty
            flags.append(entry.label)
        }

        let emDashCount = text.filter { $0 == "—" }.count
        if emDashCount > 0 {
            score -= min(24, emDashCount * 8)
            flags.append("\(emDashCount) em-dash\(emDashCount == 1 ? "" : "es")")
        }

        let curlyCount = text.filter { $0 == "\u{201C}" || $0 == "\u{201D}" || $0 == "\u{2018}" || $0 == "\u{2019}" }.count
        if curlyCount > 0 {
            score -= min(10, curlyCount * 2)
            flags.append("Smart/curly quotes")
        }

        let semicolonCount = text.filter { $0 == ";" }.count
        if semicolonCount >= 2 {
            score -= min(12, (semicolonCount - 1) * 5)
            flags.append("Heavy semicolon usage")
        }

        // Detect bullet/list formatting common in LLM replies.
        let lines = text.components(separatedBy: .newlines)
        let bulletLines = lines.filter { line in
            let t = line.trimmingCharacters(in: .whitespaces)
            return t.hasPrefix("- ") || t.hasPrefix("* ") || t.hasPrefix("• ")
        }.count
        if bulletLines >= 3 {
            score -= 10
            flags.append("Multi-bullet formatting")
        }

        // Detect LinkedIn "broetry" (5+ tiny single-line paragraphs).
        let nonEmptyLines = lines.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        if nonEmptyLines.count >= 6 {
            let shortCount = nonEmptyLines.filter { $0.count < 55 }.count
            if Double(shortCount) / Double(nonEmptyLines.count) > 0.75 {
                score -= 12
                flags.append("Short one-line \"broetry\" pacing")
            }
        }

        // Check sentence-length burstiness when there are 4+ sentences.
        let sentences = text
            .split(whereSeparator: { ".!?".contains($0) })
            .map { $0.split(whereSeparator: \.isWhitespace).count }
            .filter { $0 >= 3 }
        if sentences.count >= 5 {
            let mean = Double(sentences.reduce(0, +)) / Double(sentences.count)
            let variance = sentences.reduce(0.0) { $0 + pow(Double($1) - mean, 2) } / Double(sentences.count)
            let stdDev = sqrt(variance)
            if mean > 12 && stdDev < 2.2 {
                score -= 8
                flags.append("Uniform sentence rhythm")
            }
        }

        let clamped = max(0, min(100, score))
        return HumanityReport(score: clamped, flags: flags)
    }
}
