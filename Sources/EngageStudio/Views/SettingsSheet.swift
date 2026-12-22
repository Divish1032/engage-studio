import AppKit
import SwiftUI

struct SettingsSheet: View {
    @Bindable var state: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var draftSettings: AppSettings = .defaultValue

    private var modelPickerOptions: [AgyModelOption] {
        var options = state.availableModels
        if !options.contains(where: { $0.id == draftSettings.selectedModel }) && !draftSettings.selectedModel.isEmpty {
            options.insert(
                AgyModelOption(id: draftSettings.selectedModel, displayName: "\(draftSettings.selectedModel) (saved)"),
                at: 0
            )
        }
        if options.isEmpty {
            options = [
                AgyModelOption(id: "gemini-4-neon-high", displayName: "Gemini Neon (High)"),
                AgyModelOption(id: "gemini-4-neon-medium", displayName: "Gemini Neon (Medium)"),
                AgyModelOption(id: "gemini-4-neon-low", displayName: "Gemini Neon (Low)"),
                AgyModelOption(id: "gemini-4-carbon-high", displayName: "Gemini Carbon (High)"),
                AgyModelOption(id: "claude-sonnet-5-5-high", displayName: "Claude Sonnet 5.5 (High)"),
                AgyModelOption(id: "claude-opus-5-5-high", displayName: "Claude Opus 5.5 (High)")
            ]
        }
        return options
    }

    private var hasEmbeddedEffort: Bool {
        AgyClient.modelHasEmbeddedEffort(draftSettings.selectedModel)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Settings")
                        .font(.title3.weight(.semibold))
                    Text("Configure the agy CLI, model defaults, and Engage Studio data.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Save") {
                    state.updateSettings(draftSettings)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
            .padding(16)

            Divider()

            Form {
                Section("agy CLI Engine") {
                    HStack {
                        TextField("Auto-detect (/Applications/Gemini.app/Contents/Helpers/agy)", text: $draftSettings.agyPathOverride)
                            .textFieldStyle(.roundedBorder)
                        Button("Browse...") {
                            chooseAgyBinary()
                        }
                    }

                    let resolved = AgyClient.resolveBinaryPath(pathOverride: draftSettings.agyPathOverride)
                    HStack(spacing: 8) {
                        Image(systemName: resolved != nil ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                            .foregroundStyle(resolved != nil ? .green : .orange)
                        Text(resolved ?? "agy CLI not found on disk")
                            .font(.caption.monospaced())
                            .foregroundStyle(resolved != nil ? Color.secondary : Color.orange)
                            .lineLimit(1)
                        Spacer()
                        Button {
                            Task {
                                await state.refreshAvailableModels(pathOverride: draftSettings.agyPathOverride)
                            }
                        } label: {
                            if state.isRefreshingModels {
                                ProgressView().controlSize(.mini)
                            } else {
                                Text("Test & Refresh Models")
                            }
                        }
                        .disabled(state.isRefreshingModels)
                    }

                    if let status = state.cliStatusMessage {
                        Text(status)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }

                Section("Model & Reasoning Effort") {
                    Picker("Model", selection: $draftSettings.selectedModel) {
                        ForEach(modelPickerOptions) { option in
                            Text("\(option.displayName)  —  \(option.id)")
                                .tag(option.id)
                        }
                    }

                    Picker("Effort Level", selection: $draftSettings.effortLevel) {
                        ForEach(AppSettings.availableEffortLevels, id: \.self) { level in
                            Text(level.capitalized).tag(level)
                        }
                    }

                    if hasEmbeddedEffort {
                        Label(
                            "This model ID already specifies an effort tier, so `--effort` is omitted automatically to avoid agy conflict errors.",
                            systemImage: "info.circle"
                        )
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    }
                }

                Section("Writing Defaults") {
                    Picker("Default Platform", selection: $draftSettings.defaultPlatformId) {
                        ForEach(state.platforms) { p in
                            Text(p.name).tag(p.id)
                        }
                    }

                    Toggle("Two-Pass Humanize by Default", isOn: $draftSettings.defaultTwoPassHumanize)
                    Toggle("Auto-Scrub AI Artifacts (em-dashes, curly quotes, meta chatter)", isOn: $draftSettings.autoScrubArtifacts)
                }

                Section("Browsing & Ad Accelerator (v\(state.browser.adAcceleratorVersion))") {
                    Toggle("Enable Ad Accelerator Protection (\(state.browser.loadedNetworkRuleCount.formatted()) rules · \(state.browser.loadedThreatDomainCount.formatted()) threat domains)", isOn: Binding(
                        get: { state.browser.contentBlockerActive },
                        set: { state.browser.setContentBlockerEnabled($0) }
                    ))
                    Toggle("Cosmetic Filtering & Site Compatibility (\(state.browser.loadedCosmeticCount.formatted()) selectors)", isOn: Binding(
                        get: { state.browser.cosmeticsEnabled },
                        set: { state.browser.setCosmeticsEnabled($0) }
                    ))
                    Toggle("Video Ad Assist (Skip / Speed Up)", isOn: Binding(
                        get: { state.browser.videoAccelEnabled },
                        set: { state.browser.setVideoAccelEnabled($0) }
                    ))
                    if state.browser.videoAccelEnabled {
                        Picker("Video Ad Speed", selection: Binding(
                            get: { state.browser.videoAccelSpeed },
                            set: { state.browser.setVideoAccelSpeed($0) }
                        )) {
                            ForEach(BrowserController.availableVideoSpeeds, id: \.self) { speed in
                                Text("\(speed)×").tag(speed)
                            }
                        }
                        Toggle("Prefer Skip Button Before Speeding Up", isOn: Binding(
                            get: { state.browser.videoPreferSkip },
                            set: { state.browser.setVideoPreferSkip($0) }
                        ))
                    }
                    Toggle("Warn Before Downloading Risky Files (.dmg, .pkg, .exe, scripts)", isOn: Binding(
                        get: { state.browser.warnRiskyDownloads },
                        set: { state.browser.setWarnRiskyDownloads($0) }
                    ))
                    Label("Apple Safe Browsing fraudulent website warning is enabled on all tabs.", systemImage: "checkmark.shield.fill")
                        .font(.caption2)
                        .foregroundStyle(.secondary)

                    if !state.browser.allowlistedHosts.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Paused Sites")
                                .font(.caption.weight(.semibold))
                            ForEach(Array(state.browser.allowlistedHosts).sorted(), id: \.self) { host in
                                HStack {
                                    Text(host).font(.caption.monospaced())
                                    Spacer()
                                    Button("Re-enable Protection") {
                                        state.browser.toggleAllowlist(for: host)
                                    }
                                    .controlSize(.mini)
                                }
                            }
                        }
                    }
                }

                Section("Saved Data & WebKit Session") {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(state.dataStore.baseDirectory.path)
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                            Text("\(state.drafts.count) drafts · \(state.platforms.count) platforms · \(state.browser.history.entries.count) history entries · persistent WebKit cookies preserved")
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                        }
                        Spacer()
                        Button("Clear History") {
                            state.browser.history.clearAll()
                            state.showToast("Cleared browsing history")
                        }
                        .disabled(state.browser.history.entries.isEmpty)
                        Button("Backup Now") {
                            state.backupDataNow()
                        }
                        Button("Reveal in Finder") {
                            state.revealDataFolder()
                        }
                    }
                }
            }
            .formStyle(.grouped)
        }
        .frame(minWidth: 620, minHeight: 500)
        .onAppear {
            draftSettings = state.settings
        }
    }

    private func chooseAgyBinary() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.showsHiddenFiles = true
        panel.directoryURL = URL(fileURLWithPath: "/Applications/Gemini.app/Contents/Helpers")
        if panel.runModal() == .OK, let url = panel.url {
            draftSettings.agyPathOverride = url.path
        }
    }
}
