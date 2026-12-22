import SwiftUI

struct PlatformManagerSheet: View {
    @Bindable var state: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var draftPlatforms: [Platform] = []
    @State private var selectedId: String = ""
    @State private var hostPatternsText: String = ""

    private var selectedIndex: Int? {
        draftPlatforms.firstIndex(where: { $0.id == selectedId })
    }

    var body: some View {
        VStack(spacing: 0) {
            // Sheet header
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Platform Manager")
                        .font(.title3.weight(.semibold))
                    Text("Manage platforms, writing guidelines, DOM selectors, and custom JS extractors.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Reset Built-Ins") {
                    resetBuiltIns()
                }
                .controlSize(.small)
                Button("Cancel") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                Button("Save Changes") {
                    commitHostPatterns()
                    state.savePlatforms(draftPlatforms)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
            .padding(16)

            Divider()

            HSplitView {
                // Left platform list
                VStack(spacing: 0) {
                    List(selection: $selectedId) {
                        ForEach(draftPlatforms) { platform in
                            HStack(spacing: 8) {
                                Image(systemName: platform.symbolName)
                                    .foregroundStyle(Color(hex: platform.accentHex))
                                    .frame(width: 18)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(platform.name)
                                        .font(.system(size: 12.5, weight: .medium))
                                    Text(platform.extractorKind.displayName)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if !platform.isEnabled {
                                    Text("Off")
                                        .font(.caption2)
                                        .foregroundStyle(.tertiary)
                                }
                            }
                            .tag(platform.id)
                            .padding(.vertical, 2)
                        }
                    }
                    .listStyle(.sidebar)

                    Divider()

                    HStack {
                        Button {
                            addCustomPlatform()
                        } label: {
                            Label("Add Platform", systemImage: "plus")
                                .font(.caption)
                        }
                        .buttonStyle(.borderless)

                        Spacer()

                        if let idx = selectedIndex, !draftPlatforms[idx].isBuiltIn {
                            Button(role: .destructive) {
                                let removed = draftPlatforms.remove(at: idx)
                                if selectedId == removed.id {
                                    selectedId = draftPlatforms.first?.id ?? ""
                                    syncHostPatterns()
                                }
                            } label: {
                                Image(systemName: "trash")
                                    .font(.caption)
                                    .foregroundStyle(.red)
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                    .padding(10)
                }
                .frame(minWidth: 200, idealWidth: 220, maxWidth: 260)

                // Right detail editor
                if let idx = selectedIndex {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) {
                            HStack {
                                Label(draftPlatforms[idx].isBuiltIn ? "Built-In Platform" : "Custom Platform", systemImage: draftPlatforms[idx].symbolName)
                                    .font(.headline)
                                    .foregroundStyle(Color(hex: draftPlatforms[idx].accentHex))
                                Spacer()
                                Toggle("Enabled", isOn: $draftPlatforms[idx].isEnabled)
                                    .toggleStyle(.switch)
                            }

                            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
                                GridRow {
                                    Text("Name").font(.caption).foregroundStyle(.secondary)
                                    TextField("Platform Name", text: $draftPlatforms[idx].name)
                                        .textFieldStyle(.roundedBorder)
                                }
                                GridRow {
                                    Text("SF Symbol").font(.caption).foregroundStyle(.secondary)
                                    HStack {
                                        TextField("globe", text: $draftPlatforms[idx].symbolName)
                                            .textFieldStyle(.roundedBorder)
                                        Image(systemName: draftPlatforms[idx].symbolName)
                                            .frame(width: 24)
                                            .foregroundStyle(Color(hex: draftPlatforms[idx].accentHex))
                                    }
                                }
                                GridRow {
                                    Text("Accent Hex").font(.caption).foregroundStyle(.secondary)
                                    HStack {
                                        TextField("#FF4500", text: $draftPlatforms[idx].accentHex)
                                            .textFieldStyle(.roundedBorder)
                                            .font(.body.monospaced())
                                        RoundedRectangle(cornerRadius: 4)
                                            .fill(Color(hex: draftPlatforms[idx].accentHex))
                                            .frame(width: 28, height: 22)
                                    }
                                }
                                GridRow {
                                    Text("Home URL").font(.caption).foregroundStyle(.secondary)
                                    TextField("https://...", text: $draftPlatforms[idx].homeURL)
                                        .textFieldStyle(.roundedBorder)
                                }
                                GridRow {
                                    Text("Host Patterns").font(.caption).foregroundStyle(.secondary)
                                    TextField("comma-separated, e.g. reddit.com, redd.it", text: $hostPatternsText)
                                        .textFieldStyle(.roundedBorder)
                                }
                                GridRow {
                                    Text("Extractor").font(.caption).foregroundStyle(.secondary)
                                    Picker("Extractor", selection: $draftPlatforms[idx].extractorKind) {
                                        ForEach(ExtractorKind.allCases) { kind in
                                            Text(kind.displayName).tag(kind)
                                        }
                                    }
                                    .labelsHidden()
                                }
                            }

                            Divider()

                            VStack(alignment: .leading, spacing: 6) {
                                Text("Writing Guidelines")
                                    .font(.caption.weight(.semibold))
                                TextEditor(text: $draftPlatforms[idx].writingGuidelines)
                                    .font(.system(size: 12))
                                    .frame(minHeight: 96)
                                    .scrollContentBackground(.hidden)
                                    .padding(6)
                                    .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
                                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.primary.opacity(0.10)))
                            }

                            VStack(alignment: .leading, spacing: 8) {
                                Text("Custom CSS Selectors")
                                    .font(.caption.weight(.semibold))
                                selectorField("Title", text: $draftPlatforms[idx].customSelectors.titleSelector)
                                selectorField("Author", text: $draftPlatforms[idx].customSelectors.authorSelector)
                                selectorField("Body", text: $draftPlatforms[idx].customSelectors.bodySelector)
                                selectorField("Comments", text: $draftPlatforms[idx].customSelectors.commentSelector)
                                selectorField("Reply Input", text: $draftPlatforms[idx].customSelectors.replyInputSelector)
                            }

                            VStack(alignment: .leading, spacing: 6) {
                                Text("Custom Extractor JS (optional — receives `selectors`, `selectedText`)")
                                    .font(.caption.weight(.semibold))
                                TextEditor(text: $draftPlatforms[idx].customExtractorJS)
                                    .font(.system(size: 11.5, design: .monospaced))
                                    .frame(minHeight: 90)
                                    .scrollContentBackground(.hidden)
                                    .padding(6)
                                    .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
                                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.primary.opacity(0.10)))
                            }
                        }
                        .padding(16)
                    }
                } else {
                    ContentUnavailableView("Select a Platform", systemImage: "square.stack.3d.up")
                }
            }
        }
        .frame(minWidth: 760, minHeight: 560)
        .onAppear {
            draftPlatforms = state.platforms
            selectedId = state.selectedPlatformId
            syncHostPatterns()
        }
        .onChange(of: selectedId) { oldValue, _ in
            if let oldIdx = draftPlatforms.firstIndex(where: { $0.id == oldValue }) {
                draftPlatforms[oldIdx].hostPatterns = parseHostPatterns(hostPatternsText)
            }
            syncHostPatterns()
        }
    }

    private func selectorField(_ label: String, text: Binding<String>) -> some View {
        HStack(spacing: 10) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(width: 72, alignment: .leading)
            TextField(label, text: text)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 11.5, design: .monospaced))
        }
    }

    private func parseHostPatterns(_ text: String) -> [String] {
        text.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private func syncHostPatterns() {
        if let idx = selectedIndex {
            hostPatternsText = draftPlatforms[idx].hostPatterns.joined(separator: ", ")
        } else {
            hostPatternsText = ""
        }
    }

    private func commitHostPatterns() {
        if let idx = selectedIndex {
            draftPlatforms[idx].hostPatterns = parseHostPatterns(hostPatternsText)
        }
    }

    private func addCustomPlatform() {
        commitHostPatterns()
        let slug = "custom-\(UUID().uuidString.prefix(6).lowercased())"
        let newPlatform = Platform(
            id: slug,
            name: "New Platform",
            symbolName: "globe",
            accentHex: "#6366F1",
            homeURL: "https://example.com",
            hostPatterns: ["example.com"],
            extractorKind: .genericWeb,
            isBuiltIn: false,
            isEnabled: true,
            writingGuidelines: "Match the tone of this community in plain, natural human prose."
        )
        draftPlatforms.append(newPlatform)
        selectedId = newPlatform.id
        syncHostPatterns()
    }

    private func resetBuiltIns() {
        let customOnes = draftPlatforms.filter { !$0.isBuiltIn }
        draftPlatforms = Platform.builtInPlatforms + customOnes
        if !draftPlatforms.contains(where: { $0.id == selectedId }) {
            selectedId = draftPlatforms.first?.id ?? ""
        }
        syncHostPatterns()
    }
}
