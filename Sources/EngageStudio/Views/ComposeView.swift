import SwiftUI

struct ComposeView: View {
    @Bindable var state: AppState

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                modeAndPlatformHeader
                contextCard
                voiceCard
                steeringCard
                generateButtonRow

                if let error = state.generationError {
                    SectionCard {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.octagon.fill")
                                .foregroundStyle(.red)
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Generation Error")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.red)
                                Text(error)
                                    .font(.caption)
                                    .textSelection(.enabled)
                                    .foregroundStyle(.primary)
                            }
                            Spacer()
                            Button {
                                state.generationError = nil
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.caption2)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                if !state.generatedAlternates.isEmpty || !state.editableBody.isEmpty {
                    outputCard
                }
            }
            .padding(12)
        }
    }

    private var modeAndPlatformHeader: some View {
        HStack(spacing: 8) {
            Picker("Mode", selection: $state.draftKind) {
                ForEach(DraftKind.allCases) { kind in
                    Label(kind.displayName, systemImage: kind.symbolName)
                        .tag(kind)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            Spacer(minLength: 4)

            HStack(spacing: 4) {
                Image(systemName: state.activePlatform.symbolName)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Color(hex: state.activePlatform.accentHex))
                Text(state.activePlatform.name)
                    .font(.caption.weight(.medium))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color(hex: state.activePlatform.accentHex).opacity(0.12), in: Capsule())
        }
    }

    private var contextCard: some View {
        SectionCard {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("Page Context", systemImage: "doc.text.magnifyingglass")
                        .font(.caption.weight(.semibold))
                    Spacer()
                    Toggle("Manual", isOn: $state.useManualContext)
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                        .font(.caption2)
                }

                HStack(spacing: 6) {
                    TextField("Community (e.g. r/OpenAI, owner/repo)", text: $state.communityOverride)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption)
                }

                if state.useManualContext {
                    TextEditor(text: $state.manualContext)
                        .font(.system(size: 12))
                        .frame(minHeight: 84, maxHeight: 140)
                        .scrollContentBackground(.hidden)
                        .padding(6)
                        .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.primary.opacity(0.10)))
                } else if state.extractedContext.hasContent {
                    VStack(alignment: .leading, spacing: 4) {
                        if !state.extractedContext.title.isEmpty {
                            Text(state.extractedContext.title)
                                .font(.caption.weight(.semibold))
                                .lineLimit(2)
                        }
                        HStack(spacing: 6) {
                            if !state.extractedContext.community.isEmpty {
                                Text(state.extractedContext.community)
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(Color(hex: state.activePlatform.accentHex))
                            }
                            if !state.extractedContext.author.isEmpty {
                                Text("by \(state.extractedContext.author)")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            if !state.extractedContext.comments.isEmpty {
                                Text("· \(state.extractedContext.comments.count) comments")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        if !state.extractedContext.selectedText.isEmpty {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Focused Highlight")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.blue)
                                Text(state.extractedContext.selectedText)
                                    .font(.caption2)
                                    .lineLimit(3)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(6)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.blue.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
                        } else if !state.extractedContext.body.isEmpty {
                            Text(state.extractedContext.body)
                                .font(.caption2)
                                .lineLimit(3)
                                .foregroundStyle(.secondary)
                        }
                    }
                } else {
                    Text("Navigate to a post or thread and extract context, highlight text on the page, or toggle Manual.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 6) {
                    Button {
                        Task { await state.extractActivePageContext() }
                    } label: {
                        Label("Extract Page", systemImage: "arrow.triangle.2.circlepath")
                            .font(.caption2)
                    }
                    .controlSize(.small)

                    Button {
                        Task { await state.pullSelectedTextAsContext() }
                    } label: {
                        Label("Use Selection", systemImage: "selection.pin.in.out")
                            .font(.caption2)
                    }
                    .controlSize(.small)

                    Spacer()
                }
            }
        }
    }

    private var voiceCard: some View {
        SectionCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Persona", systemImage: "person.wave.2")
                        .font(.caption.weight(.semibold))
                    Spacer()
                    Picker("Persona", selection: $state.selectedPersonaId) {
                        ForEach(Persona.builtInPersonas) { persona in
                            Text(persona.name).tag(persona.id)
                        }
                    }
                    .labelsHidden()
                    .controlSize(.small)
                    .frame(maxWidth: 190)
                }

                Text(state.activePersona.summary)
                    .font(.caption2)
                    .foregroundStyle(.secondary)

                Divider()

                Text("Tones")
                    .font(.caption.weight(.semibold))

                FlowLayout(spacing: 5) {
                    ForEach(Persona.availableTones, id: \.self) { tone in
                        let selected = state.selectedTones.contains(tone)
                        Button {
                            state.toggleTone(tone)
                        } label: {
                            Text(tone)
                                .font(.system(size: 11, weight: selected ? .semibold : .regular))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(
                                    Capsule()
                                        .fill(selected ? Color.accentColor : Color.primary.opacity(0.06))
                                )
                                .foregroundStyle(selected ? .white : .primary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var steeringCard: some View {
        SectionCard {
            VStack(alignment: .leading, spacing: 8) {
                Label("Steering Prompt", systemImage: "sparkles")
                    .font(.caption.weight(.semibold))

                ZStack(alignment: .topLeading) {
                    if state.steeringPrompt.isEmpty {
                        Text("Optional: what angle, personal detail, or take should the drafts hit?")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .allowsHitTesting(false)
                    }
                    TextEditor(text: $state.steeringPrompt)
                        .font(.system(size: 12.5))
                        .frame(minHeight: 68, maxHeight: 130)
                        .scrollContentBackground(.hidden)
                        .padding(4)
                }
                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.primary.opacity(0.10)))

                HStack(spacing: 12) {
                    Toggle("2-Pass Humanize", isOn: $state.twoPassHumanize)
                        .font(.caption2)
                        .controlSize(.mini)
                    Toggle("Scrub Artifacts", isOn: $state.scrubArtifacts)
                        .font(.caption2)
                        .controlSize(.mini)
                    Spacer()
                }

                HStack(spacing: 6) {
                    Circle()
                        .fill(state.detectedAgyPath != nil ? Color.green : Color.orange)
                        .frame(width: 6, height: 6)
                    Text(state.settings.selectedModel)
                        .font(.caption2.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer()
                    Button("Settings") {
                        state.showSettingsSheet = true
                    }
                    .buttonStyle(.link)
                    .font(.caption2)
                }
            }
        }
    }

    private var generateButtonRow: some View {
        HStack(spacing: 8) {
            if state.isGenerating {
                Button {
                    state.cancelGeneration()
                } label: {
                    HStack(spacing: 6) {
                        ProgressView()
                            .controlSize(.small)
                        Text(phaseLabel)
                            .font(.system(size: 12.5, weight: .semibold))
                        Spacer()
                        Text("Cancel")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
            } else {
                Button {
                    state.startGeneration()
                } label: {
                    Label("Generate \(state.draftKind == .newPost ? "Post" : "Reply") Drafts", systemImage: "wand.and.stars")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color(hex: state.activePlatform.accentHex))
                .controlSize(.large)
                .keyboardShortcut(.return, modifiers: .command)
            }
        }
    }

    private var phaseLabel: String {
        switch state.generationPhase {
        case .idle: return ""
        case .drafting: return "Pass 1: Drafting 3 angles..."
        case .humanizing: return "Pass 2: Humanizing prose..."
        case .scoring: return "Scrubbing & scoring..."
        }
    }

    private var outputCard: some View {
        SectionCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Draft Studio", systemImage: "doc.richtext")
                        .font(.caption.weight(.semibold))
                    Spacer()
                    if let report = state.currentHumanityReport {
                        HumanityBadge(report: report)
                    }
                }

                if state.generatedAlternates.count > 1 {
                    HStack(spacing: 5) {
                        ForEach(Array(state.generatedAlternates.enumerated()), id: \.element.id) { idx, alt in
                            let selected = idx == state.selectedAlternateIndex
                            Button {
                                state.selectAlternate(index: idx)
                            } label: {
                                Text(alt.label)
                                    .font(.system(size: 11, weight: selected ? .semibold : .regular))
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4)
                                    .frame(maxWidth: .infinity)
                                    .background(
                                        RoundedRectangle(cornerRadius: 6)
                                            .fill(selected ? Color(hex: state.activePlatform.accentHex).opacity(0.18) : Color.primary.opacity(0.05))
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 6)
                                            .stroke(selected ? Color(hex: state.activePlatform.accentHex).opacity(0.55) : Color.clear, lineWidth: 1)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                if state.draftKind == .newPost {
                    TextField(
                        "Post title",
                        text: Binding(
                            get: { state.editableTitle },
                            set: { state.updateEditableTitle($0) }
                        )
                    )
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12.5, weight: .semibold))
                }

                TextEditor(
                    text: Binding(
                        get: { state.editableBody },
                        set: { state.updateEditableBody($0) }
                    )
                )
                .font(.system(size: 12.5))
                .frame(minHeight: 140, maxHeight: 280)
                .scrollContentBackground(.hidden)
                .padding(6)
                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.primary.opacity(0.10)))

                HStack(spacing: 8) {
                    Text("\(state.editableBody.count) chars")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                    if let meta = state.lastGenerationMeta {
                        Text("· \(meta)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    Button("Scrub") {
                        state.scrubCurrentDraft()
                    }
                    .buttonStyle(.link)
                    .font(.caption2)
                }

                HStack(spacing: 6) {
                    Button {
                        Task { await state.insertIntoActivePage(state.editableBody) }
                    } label: {
                        Label("Insert", systemImage: "arrow.down.doc.fill")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)

                    Button {
                        let text = state.draftKind == .newPost && !state.editableTitle.isEmpty
                            ? "\(state.editableTitle)\n\n\(state.editableBody)"
                            : state.editableBody
                        state.copyText(text)
                    } label: {
                        Label("Copy", systemImage: "doc.on.doc")
                            .font(.caption.weight(.medium))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button {
                        state.saveCurrentDraft()
                    } label: {
                        Label("Save", systemImage: "bookmark.fill")
                            .font(.caption.weight(.medium))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Spacer()
                }
            }
        }
    }
}
