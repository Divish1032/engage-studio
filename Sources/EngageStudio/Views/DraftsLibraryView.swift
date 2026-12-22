import SwiftUI

struct DraftsLibraryView: View {
    @Bindable var state: AppState
    @State private var searchText = ""
    @State private var kindFilter: KindFilter = .all
    @State private var platformFilterId: String = "all"
    @State private var expandedDraftId: UUID?
    @State private var pendingDeleteDraft: Draft?

    enum KindFilter: String, CaseIterable, Identifiable {
        case all = "All"
        case reply = "Replies"
        case newPost = "Posts"
        var id: String { rawValue }
    }

    private var filteredDrafts: [Draft] {
        state.drafts.filter { draft in
            switch kindFilter {
            case .all: break
            case .reply: if draft.kind != .reply { return false }
            case .newPost: if draft.kind != .newPost { return false }
            }
            if platformFilterId != "all" && draft.platformId != platformFilterId {
                return false
            }
            let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if q.isEmpty { return true }
            return draft.title.lowercased().contains(q)
                || draft.body.lowercased().contains(q)
                || draft.community.lowercased().contains(q)
                || draft.platformName.lowercased().contains(q)
                || draft.personaName.lowercased().contains(q)
                || draft.tones.contains(where: { $0.lowercased().contains(q) })
        }
    }

    private static let relativeFormatter: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .abbreviated
        return f
    }()

    var body: some View {
        VStack(spacing: 0) {
            filterHeader
            Divider()

            if filteredDrafts.isEmpty {
                ContentUnavailableView(
                    searchText.isEmpty ? "No Saved Drafts" : "No Matching Drafts",
                    systemImage: searchText.isEmpty ? "tray" : "magnifyingglass",
                    description: Text(searchText.isEmpty
                        ? "Generate a draft in Compose and click Save to keep it here."
                        : "Try clearing the search query or changing filters.")
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(filteredDrafts) { draft in
                            draftCard(draft)
                        }
                    }
                    .padding(12)
                }
            }
        }
        .confirmationDialog(
            "Delete Draft?",
            isPresented: Binding(
                get: { pendingDeleteDraft != nil },
                set: { if !$0 { pendingDeleteDraft = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                if let draft = pendingDeleteDraft {
                    state.deleteDraft(draft)
                }
                pendingDeleteDraft = nil
            }
            Button("Cancel", role: .cancel) {
                pendingDeleteDraft = nil
            }
        } message: {
            Text("This removes the draft from drafts.json permanently.")
        }
    }

    private var filterHeader: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .font(.caption)
                TextField("Search drafts, communities, tones...", text: $searchText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                            .font(.caption)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color.primary.opacity(0.10)))

            HStack(spacing: 6) {
                Picker("Kind", selection: $kindFilter) {
                    ForEach(KindFilter.allCases) { f in
                        Text(f.rawValue).tag(f)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .controlSize(.small)

                Picker("Platform", selection: $platformFilterId) {
                    Text("All Sites").tag("all")
                    ForEach(state.platforms) { p in
                        Text(p.name).tag(p.id)
                    }
                }
                .labelsHidden()
                .controlSize(.small)
                .frame(maxWidth: 118)
            }
        }
        .padding(10)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func platformAccent(for platformId: String) -> Color {
        if let match = state.platforms.first(where: { $0.id == platformId }) {
            return Color(hex: match.accentHex)
        }
        return .secondary
    }

    private func draftCard(_ draft: Draft) -> some View {
        let isExpanded = expandedDraftId == draft.id
        let accent = platformAccent(for: draft.platformId)

        return SectionCard {
            VStack(alignment: .leading, spacing: 8) {
                // Header row (click to expand/collapse)
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        expandedDraftId = isExpanded ? nil : draft.id
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(accent)
                                .frame(width: 7, height: 7)
                            Text(draft.community.isEmpty ? draft.platformName : draft.community)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(accent)
                            Text(draft.kind.displayName)
                                .font(.system(size: 10, weight: .medium))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Color.primary.opacity(0.07), in: Capsule())
                                .foregroundStyle(.secondary)
                            Spacer()
                            HumanityBadge(score: draft.humanityScore, flags: HumanityScorer.analyze(draft.body).flags)
                        }

                        Text(draft.displayTitle)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(isExpanded ? 4 : 2)
                            .multilineTextAlignment(.leading)

                        if !isExpanded && !draft.title.isEmpty {
                            Text(draft.body)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                        }

                        HStack(spacing: 6) {
                            Text(draft.personaName)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            if draft.alternates.count > 1 {
                                Text("· \(draft.alternates.count) alts")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(Self.relativeFormatter.localizedString(for: draft.updatedAt, relativeTo: Date()))
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                            Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if isExpanded {
                    Divider()

                    // Active draft body
                    Text(draft.body)
                        .font(.system(size: 12))
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)

                    if !draft.tones.isEmpty {
                        FlowLayout(spacing: 4) {
                            ForEach(draft.tones, id: \.self) { tone in
                                Text(tone)
                                    .font(.system(size: 10, weight: .medium))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.primary.opacity(0.06), in: Capsule())
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }

                    // Alternates list
                    if !draft.alternates.isEmpty {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("Alternates")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)

                            ForEach(draft.alternates) { alt in
                                let isActive = alt.body == draft.body
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text(alt.label)
                                            .font(.caption2.weight(.semibold))
                                            .foregroundStyle(isActive ? accent : .primary)
                                        if isActive {
                                            Text("Active")
                                                .font(.system(size: 9, weight: .bold))
                                                .padding(.horizontal, 5)
                                                .padding(.vertical, 1)
                                                .background(accent.opacity(0.18), in: Capsule())
                                                .foregroundStyle(accent)
                                        }
                                        Spacer()
                                        if !isActive {
                                            Button("Use") {
                                                state.swapDraftAlternate(draftId: draft.id, alternate: alt)
                                            }
                                            .controlSize(.mini)
                                            .buttonStyle(.bordered)
                                        }
                                        Button {
                                            let full = draft.kind == .newPost && !(alt.title ?? "").isEmpty
                                                ? "\(alt.title!)\n\n\(alt.body)"
                                                : alt.body
                                            state.copyText(full, label: "Copied \"\(alt.label)\"")
                                        } label: {
                                            Image(systemName: "doc.on.doc")
                                                .font(.caption2)
                                        }
                                        .buttonStyle(.borderless)
                                    }
                                    if let altTitle = alt.title, !altTitle.isEmpty {
                                        Text(altTitle)
                                            .font(.caption2.weight(.medium))
                                            .foregroundStyle(.primary)
                                    }
                                    Text(alt.body)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(3)
                                }
                                .padding(7)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 7)
                                        .fill(isActive ? accent.opacity(0.08) : Color.primary.opacity(0.03))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7)
                                        .stroke(isActive ? accent.opacity(0.35) : Color.primary.opacity(0.06), lineWidth: 0.75)
                                )
                            }
                        }
                    }

                    // Action bar
                    HStack(spacing: 6) {
                        Button {
                            Task { await state.insertIntoActivePage(draft.body) }
                        } label: {
                            Label("Insert", systemImage: "arrow.down.doc")
                                .font(.caption2.weight(.medium))
                        }
                        .controlSize(.small)
                        .buttonStyle(.bordered)

                        Button {
                            let full = draft.kind == .newPost && !draft.title.isEmpty
                                ? "\(draft.title)\n\n\(draft.body)"
                                : draft.body
                            state.copyText(full)
                        } label: {
                            Label("Copy", systemImage: "doc.on.doc")
                                .font(.caption2.weight(.medium))
                        }
                        .controlSize(.small)
                        .buttonStyle(.bordered)

                        Button {
                            state.loadDraftIntoComposer(draft)
                        } label: {
                            Label("Edit", systemImage: "pencil")
                                .font(.caption2.weight(.medium))
                        }
                        .controlSize(.small)
                        .buttonStyle(.bordered)

                        if !draft.sourceURL.isEmpty {
                            Button {
                                state.openDraftSourceURL(draft.sourceURL)
                            } label: {
                                Image(systemName: "arrow.up.right.square")
                                    .font(.caption)
                            }
                            .buttonStyle(.borderless)
                            .help("Open source URL in browser")
                        }

                        Spacer()

                        Button(role: .destructive) {
                            pendingDeleteDraft = draft
                        } label: {
                            Image(systemName: "trash")
                                .font(.caption)
                                .foregroundStyle(.red.opacity(0.85))
                        }
                        .buttonStyle(.borderless)
                        .help("Delete draft")
                    }
                }
            }
        }
    }
}
