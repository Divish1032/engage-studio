import Foundation
import Observation

public struct HistoryEntry: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var url: String
    public var host: String
    public var title: String
    public var visitCount: Int
    public var lastVisitedAt: Date

    public init(
        id: UUID = UUID(),
        url: String,
        host: String,
        title: String,
        visitCount: Int = 1,
        lastVisitedAt: Date = Date()
    ) {
        self.id = id
        self.url = url
        self.host = host
        self.title = title
        self.visitCount = visitCount
        self.lastVisitedAt = lastVisitedAt
    }

    public var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty && trimmed != "Untitled" && trimmed != "Loading..." {
            return trimmed
        }
        return host.isEmpty ? url : host
    }
}

public struct TopSiteSummary: Identifiable, Equatable, Sendable {
    public var id: String { host }
    public let host: String
    public let url: String
    public let title: String
    public let totalVisits: Int
    public let lastVisitedAt: Date

    public var displayName: String {
        let base = host.split(separator: ".").first.map(String.init) ?? host
        if base.count <= 3 {
            return base.uppercased()
        }
        return base.prefix(1).uppercased() + base.dropFirst()
    }
}

@MainActor
@Observable
public final class HistoryStore {
    public private(set) var entries: [HistoryEntry] = []

    @ObservationIgnored
    public let fileURL: URL
    @ObservationIgnored
    private var saveTask: Task<Void, Never>?
    @ObservationIgnored
    private let maxEntries: Int

    public static var defaultFileURL: URL {
        DataStore.defaultDirectory.appendingPathComponent("history.json")
    }

    public init(fileURL: URL = HistoryStore.defaultFileURL, maxEntries: Int = 1500) {
        self.fileURL = fileURL
        self.maxEntries = maxEntries
        self.entries = Self.load(from: fileURL)
    }

    // MARK: - Recording & Mutation

    public func recordVisit(url: URL, title: String?) {
        guard Self.shouldRecord(url: url) else { return }
        let normalizedURL = Self.normalizedURLString(url)
        let host = ThreatGuard.normalizedHost(from: url)
        guard !host.isEmpty else { return }
        let cleanTitle = Self.cleanTitle(title)
        let now = Date()

        if let idx = entries.firstIndex(where: { $0.url == normalizedURL }) {
            var entry = entries.remove(at: idx)
            entry.visitCount += 1
            entry.lastVisitedAt = now
            if !cleanTitle.isEmpty {
                entry.title = cleanTitle
            }
            entries.insert(entry, at: 0)
        } else {
            let entry = HistoryEntry(
                url: normalizedURL,
                host: host,
                title: cleanTitle,
                visitCount: 1,
                lastVisitedAt: now
            )
            entries.insert(entry, at: 0)
            if entries.count > maxEntries {
                entries.removeLast(entries.count - maxEntries)
            }
        }
        scheduleSave()
    }

    public func updateTitle(for url: URL, title: String?) {
        guard Self.shouldRecord(url: url) else { return }
        let cleanTitle = Self.cleanTitle(title)
        guard !cleanTitle.isEmpty else { return }
        let normalizedURL = Self.normalizedURLString(url)

        if let idx = entries.firstIndex(where: { $0.url == normalizedURL }) {
            if entries[idx].title != cleanTitle {
                entries[idx].title = cleanTitle
                scheduleSave()
            }
        }
    }

    public func removeEntry(id: UUID) {
        entries.removeAll(where: { $0.id == id })
        scheduleSave()
    }

    public func removeHost(_ host: String) {
        let lower = host.lowercased()
        entries.removeAll(where: { $0.host.lowercased() == lower })
        scheduleSave()
    }

    public func clearAll() {
        entries.removeAll()
        persistNow()
    }

    // MARK: - Queries

    public func recentSites(limit: Int = 8) -> [HistoryEntry] {
        Array(entries.sorted(by: { $0.lastVisitedAt > $1.lastVisitedAt }).prefix(limit))
    }

    public func mostVisitedSites(limit: Int = 8) -> [TopSiteSummary] {
        var buckets: [String: (visits: Int, bestEntry: HistoryEntry, latest: Date)] = [:]
        for entry in entries {
            let key = entry.host.lowercased()
            if var existing = buckets[key] {
                existing.visits += entry.visitCount
                if entry.lastVisitedAt > existing.latest {
                    existing.latest = entry.lastVisitedAt
                }
                // Prefer the shortest/cleanest path (e.g. site homepage) or highest-visited page on that host.
                let candidateIsRoot = Self.isRootURL(entry.url)
                let currentIsRoot = Self.isRootURL(existing.bestEntry.url)
                if (candidateIsRoot && !currentIsRoot) ||
                    (candidateIsRoot == currentIsRoot && entry.visitCount > existing.bestEntry.visitCount) {
                    existing.bestEntry = entry
                }
                buckets[key] = existing
            } else {
                buckets[key] = (entry.visitCount, entry, entry.lastVisitedAt)
            }
        }

        return buckets.map { host, info in
            TopSiteSummary(
                host: host,
                url: info.bestEntry.url,
                title: info.bestEntry.displayTitle,
                totalVisits: info.visits,
                lastVisitedAt: info.latest
            )
        }
        .sorted { lhs, rhs in
            if lhs.totalVisits != rhs.totalVisits {
                return lhs.totalVisits > rhs.totalVisits
            }
            return lhs.lastVisitedAt > rhs.lastVisitedAt
        }
        .prefix(limit)
        .map { $0 }
    }

    public func suggestions(for rawQuery: String, limit: Int = 8) -> [HistoryEntry] {
        let query = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if query.isEmpty {
            return recentSites(limit: limit)
        }

        let tokens = query.split(whereSeparator: \.isWhitespace).map(String.init)
        var scored: [(entry: HistoryEntry, score: Double)] = []

        for entry in entries {
            let host = entry.host.lowercased()
            let title = entry.title.lowercased()
            let url = entry.url.lowercased()

            // Every token must match at least one field.
            let allMatch = tokens.allSatisfy { tok in
                host.contains(tok) || title.contains(tok) || url.contains(tok)
            }
            guard allMatch else { continue }

            var score = 0.0
            if host.hasPrefix(query) { score += 120 }
            else if host.contains(query) { score += 80 }
            if title.hasPrefix(query) { score += 60 }
            else if title.contains(query) { score += 45 }
            if url.contains(query) { score += 25 }

            score += min(30.0, log2(Double(entry.visitCount) + 1.0) * 8.0)
            let ageHours = max(0.0, Date().timeIntervalSince(entry.lastVisitedAt) / 3600.0)
            score += max(0.0, 20.0 - ageHours * 0.25)

            scored.append((entry, score))
        }

        return scored
            .sorted { lhs, rhs in
                if lhs.score != rhs.score { return lhs.score > rhs.score }
                return lhs.entry.lastVisitedAt > rhs.entry.lastVisitedAt
            }
            .prefix(limit)
            .map(\.entry)
    }

    // MARK: - Persistence

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 600_000_000)
            guard !Task.isCancelled else { return }
            self?.persistNow()
        }
    }

    public func persistNow() {
        let snapshot = entries
        let target = fileURL
        do {
            try FileManager.default.createDirectory(
                at: target.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(snapshot)
            try data.write(to: target, options: .atomic)
        } catch {
            // Non-fatal; keep in-memory history intact.
        }
    }

    private static func load(from url: URL) -> [HistoryEntry] {
        guard FileManager.default.fileExists(atPath: url.path),
              let data = try? Data(contentsOf: url) else {
            return []
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { dec in
            let container = try dec.singleValueContainer()
            let str = try container.decode(String.self)
            if let d = try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(str) {
                return d
            }
            if let d = try? Date.ISO8601FormatStyle(includingFractionalSeconds: false).parse(str) {
                return d
            }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid ISO-8601 date: \(str)")
        }
        return (try? decoder.decode([HistoryEntry].self, from: data)) ?? []
    }

    // MARK: - Helpers

    private static func shouldRecord(url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
            return false
        }
        let abs = url.absoluteString.lowercased()
        if abs == "about:blank" || abs.isEmpty { return false }
        return true
    }

    private static func normalizedURLString(_ url: URL) -> String {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return url.absoluteString
        }
        components.fragment = nil
        if components.path.isEmpty {
            components.path = "/"
        }
        return components.string ?? url.absoluteString
    }

    private static func isRootURL(_ urlString: String) -> Bool {
        guard let url = URL(string: urlString) else { return false }
        return url.path.isEmpty || url.path == "/"
    }

    private static func cleanTitle(_ raw: String?) -> String {
        let trimmed = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed == "New Tab" || trimmed == "Loading..." || trimmed == "Untitled" {
            return ""
        }
        return trimmed
    }
}
