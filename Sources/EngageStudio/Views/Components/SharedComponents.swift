import SwiftUI

public extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b: Double
        switch cleaned.count {
        case 6:
            r = Double((int >> 16) & 0xFF) / 255.0
            g = Double((int >> 8) & 0xFF) / 255.0
            b = Double(int & 0xFF) / 255.0
        default:
            r = 0.39
            g = 0.45
            b = 0.55
        }
        self.init(.sRGB, red: r, green: g, blue: b, opacity: 1.0)
    }
}

public struct FlowLayout: Layout {
    public var spacing: CGFloat = 6

    public init(spacing: CGFloat = 6) {
        self.spacing = spacing
    }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var rowWidth: CGFloat = 0
        var rowHeight: CGFloat = 0
        var totalHeight: CGFloat = 0
        var widest: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if rowWidth > 0 && rowWidth + spacing + size.width > maxWidth {
                totalHeight += rowHeight + spacing
                widest = max(widest, rowWidth)
                rowWidth = size.width
                rowHeight = size.height
            } else {
                rowWidth = rowWidth == 0 ? size.width : rowWidth + spacing + size.width
                rowHeight = max(rowHeight, size.height)
            }
        }
        totalHeight += rowHeight
        widest = max(widest, rowWidth)
        return CGSize(width: maxWidth.isFinite ? maxWidth : widest, height: totalHeight)
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(
                at: CGPoint(x: x, y: y),
                proposal: ProposedViewSize(width: size.width, height: size.height)
            )
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

public struct HumanityBadge: View {
    public let report: HumanityReport
    @State private var showPopover = false

    public init(report: HumanityReport) {
        self.report = report
    }

    public init(score: Int, flags: [String] = []) {
        self.report = HumanityReport(score: score, flags: flags)
    }

    private var badgeColor: Color {
        if report.score >= 85 { return .green }
        if report.score >= 65 { return .orange }
        return .red
    }

    public var body: some View {
        Button {
            showPopover.toggle()
        } label: {
            HStack(spacing: 4) {
                Circle()
                    .fill(badgeColor)
                    .frame(width: 6, height: 6)
                Text("\(report.score)")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .monospacedDigit()
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(badgeColor.opacity(0.14), in: Capsule())
            .overlay(Capsule().stroke(badgeColor.opacity(0.32), lineWidth: 0.75))
            .foregroundStyle(badgeColor)
        }
        .buttonStyle(.plain)
        .help("Humanity score: \(report.score)/100 (\(report.tierLabel))")
        .popover(isPresented: $showPopover, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Humanity Score")
                        .font(.headline)
                    Spacer()
                    Text("\(report.score)/100")
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(badgeColor)
                }
                Text(report.tierLabel)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Divider()
                if report.flags.isEmpty {
                    Label("No common AI tells detected.", systemImage: "checkmark.seal.fill")
                        .font(.caption)
                        .foregroundStyle(.green)
                } else {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(report.flags, id: \.self) { flag in
                            Label(flag, systemImage: "exclamationmark.triangle.fill")
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }
                    }
                }
            }
            .padding(12)
            .frame(width: 240)
        }
    }
}

public struct SectionCard<Content: View>: View {
    private let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        content
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor).opacity(0.75))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(Color.primary.opacity(0.08), lineWidth: 1)
            )
    }
}

public struct SiteColorHelper {
    private static let palette = [
        "#EF4444", "#F97316", "#F59E0B", "#10B981",
        "#06B6D4", "#3B82F6", "#6366F1", "#8B5CF6", "#EC4899"
    ]

    public static func accentHex(for host: String, platforms: [Platform]) -> String {
        let lower = host.lowercased()
        if lower.contains("youtube") || lower.contains("youtu.be") { return "#FF0033" }
        if lower.contains("wikipedia") { return "#64748B" }
        if lower.contains("google") { return "#4285F4" }
        if let url = URL(string: "https://\(lower)"),
           let match = platforms.first(where: { $0.isEnabled && $0.matches(url: url) }) {
            return match.accentHex
        }
        var hash = 0
        for byte in lower.utf8 {
            hash = (hash &* 31 &+ Int(byte)) & 0x7FFF_FFFF
        }
        return palette[hash % palette.count]
    }

    public static func symbolName(for host: String, platforms: [Platform]) -> String? {
        let lower = host.lowercased()
        if lower.contains("youtube") || lower.contains("youtu.be") { return "play.rectangle.fill" }
        if lower.contains("wikipedia") { return "book.fill" }
        if let url = URL(string: "https://\(lower)"),
           let match = platforms.first(where: { $0.isEnabled && $0.matches(url: url) }) {
            return match.symbolName
        }
        return nil
    }
}

public struct SiteMonogramIcon: View {
    public let host: String
    public let platforms: [Platform]
    public var size: CGFloat = 24

    public init(host: String, platforms: [Platform], size: CGFloat = 24) {
        self.host = host
        self.platforms = platforms
        self.size = size
    }

    public var body: some View {
        let accent = Color(hex: SiteColorHelper.accentHex(for: host, platforms: platforms))
        let symbol = SiteColorHelper.symbolName(for: host, platforms: platforms)
        let letter = String((host.first ?? "?")).uppercased()

        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(accent.opacity(0.16))
                .frame(width: size, height: size)
            if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: size * 0.46, weight: .semibold))
                    .foregroundStyle(accent)
            } else {
                Text(letter)
                    .font(.system(size: size * 0.48, weight: .bold, design: .rounded))
                    .foregroundStyle(accent)
            }
        }
    }
}

public struct HistorySuggestionsDropdown: View {
    public let query: String
    public let suggestions: [HistoryEntry]
    public let highlightedIndex: Int?
    public let platforms: [Platform]
    public let onSelectURL: (String) -> Void
    public let onRemoveEntry: (HistoryEntry) -> Void
    public let onClearHistory: () -> Void

    @State private var hoveredId: UUID?

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var looksLikeURL: Bool {
        !trimmedQuery.isEmpty && (trimmedQuery.contains("://") || (!trimmedQuery.contains(" ") && trimmedQuery.contains(".")))
    }

    public init(
        query: String,
        suggestions: [HistoryEntry],
        highlightedIndex: Int?,
        platforms: [Platform],
        onSelectURL: @escaping (String) -> Void,
        onRemoveEntry: @escaping (HistoryEntry) -> Void,
        onClearHistory: @escaping () -> Void
    ) {
        self.query = query
        self.suggestions = suggestions
        self.highlightedIndex = highlightedIndex
        self.platforms = platforms
        self.onSelectURL = onSelectURL
        self.onRemoveEntry = onRemoveEntry
        self.onClearHistory = onClearHistory
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !trimmedQuery.isEmpty {
                Button {
                    onSelectURL(trimmedQuery)
                } label: {
                    HStack(spacing: 9) {
                        Image(systemName: looksLikeURL ? "arrow.right.circle.fill" : "magnifyingglass")
                            .font(.system(size: 13))
                            .foregroundStyle(Color.accentColor)
                            .frame(width: 22)
                        Text(looksLikeURL ? "Go to \(trimmedQuery)" : "Search Google for “\(trimmedQuery)”")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Spacer()
                        Text("Return")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if !suggestions.isEmpty {
                    Divider().padding(.horizontal, 8)
                }
            }

            if !suggestions.isEmpty {
                HStack {
                    Text(trimmedQuery.isEmpty ? "Recent History" : "Matching History")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    if trimmedQuery.isEmpty {
                        Button("Clear History") {
                            onClearHistory()
                        }
                        .buttonStyle(.link)
                        .font(.system(size: 10.5))
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 7)
                .padding(.bottom, 4)

                ForEach(Array(suggestions.enumerated()), id: \.element.id) { idx, entry in
                    let isActive = highlightedIndex == idx || hoveredId == entry.id
                    HStack(spacing: 9) {
                        SiteMonogramIcon(host: entry.host, platforms: platforms, size: 22)

                        VStack(alignment: .leading, spacing: 1) {
                            Text(entry.displayTitle)
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Text(entry.url)
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }

                        Spacer(minLength: 6)

                        if entry.visitCount > 1 {
                            Text("\(entry.visitCount)×")
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Color.primary.opacity(0.06), in: Capsule())
                        }

                        if hoveredId == entry.id {
                            Button {
                                onRemoveEntry(entry)
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 16, height: 16)
                                    .background(Circle().fill(Color.primary.opacity(0.08)))
                            }
                            .buttonStyle(.plain)
                            .help("Remove from history")
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(isActive ? Color.accentColor.opacity(0.14) : Color.clear)
                            .padding(.horizontal, 4)
                    )
                    .contentShape(Rectangle())
                    .onHover { hovering in
                        hoveredId = hovering ? entry.id : (hoveredId == entry.id ? nil : hoveredId)
                    }
                    .onTapGesture {
                        onSelectURL(entry.url)
                    }
                }
            } else if trimmedQuery.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "clock")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                    Text("Sites you visit will appear here for quick autocomplete.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
            }
        }
        .padding(.vertical, 4)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(Color.primary.opacity(0.14), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.22), radius: 14, y: 6)
    }
}
