import SwiftUI

public struct MainWorkspaceView: View {
    @Bindable var state: AppState
    @FocusState private var isAddressBarFocused: Bool
    @State private var showShieldPopover = false
    @State private var showAddressSuggestions = false
    @State private var addressHighlightIndex: Int?
    @State private var hideSuggestionsTask: Task<Void, Never>?
    @State private var confirmClearHistory = false

    public init(state: AppState) {
        self.state = state
    }

    private var effectiveSuggestionQuery: String {
        let raw = state.browser.addressBarText
        return raw == state.browser.currentURLString ? "" : raw
    }

    private var hasUserTypedQuery: Bool {
        !effectiveSuggestionQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var currentSuggestions: [HistoryEntry] {
        guard hasUserTypedQuery else { return [] }
        return state.browser.history.suggestions(for: effectiveSuggestionQuery, limit: 8)
    }

    public var body: some View {
        ZStack(alignment: .top) {
            HSplitView {
                BrowserPaneView(state: state)
                    .frame(minWidth: 520, idealWidth: 820)

                if state.isSidebarVisible {
                    StudioSidebarView(state: state)
                        .frame(minWidth: 360, idealWidth: 420, maxWidth: 520)
                }
            }

            if showAddressSuggestions && hasUserTypedQuery {
                HistorySuggestionsDropdown(
                    query: effectiveSuggestionQuery,
                    suggestions: currentSuggestions,
                    highlightedIndex: addressHighlightIndex,
                    platforms: state.platforms,
                    onSelectURL: { target in
                        dismissAddressSuggestions()
                        state.browser.load(urlString: target)
                    },
                    onRemoveEntry: { entry in
                        state.browser.history.removeEntry(id: entry.id)
                    },
                    onClearHistory: {
                        confirmClearHistory = true
                    }
                )
                .frame(maxWidth: 600)
                .padding(.top, 6)
                .padding(.horizontal, 24)
                .transition(.opacity.combined(with: .move(edge: .top)))
                .zIndex(50)
            }

            if let toast = state.toast {
                VStack {
                    Spacer()
                    HStack(spacing: 8) {
                        Image(systemName: toast.isError ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                            .foregroundStyle(toast.isError ? .red : .green)
                        Text(toast.text)
                            .font(.system(size: 12, weight: .medium))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(.regularMaterial, in: Capsule())
                    .overlay(Capsule().stroke(Color.primary.opacity(0.12), lineWidth: 0.75))
                    .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
                    .padding(.bottom, 16)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.16), value: state.toast)
        .animation(.easeOut(duration: 0.12), value: showAddressSuggestions)
        .onChange(of: state.browser.focusAddressBarToken) { _, _ in
            isAddressBarFocused = true
            // Do not open suggestions until the user actually starts typing.
            showAddressSuggestions = false
            addressHighlightIndex = nil
        }
        .onChange(of: state.browser.activeTabId) { _, _ in
            showAddressSuggestions = false
            addressHighlightIndex = nil
        }
        .onChange(of: isAddressBarFocused) { _, focused in
            if focused {
                hideSuggestionsTask?.cancel()
                showAddressSuggestions = hasUserTypedQuery
            } else {
                // Brief delay so clicks inside the dropdown register before unmounting.
                hideSuggestionsTask?.cancel()
                hideSuggestionsTask = Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 160_000_000)
                    guard !Task.isCancelled else { return }
                    if !isAddressBarFocused {
                        showAddressSuggestions = false
                        addressHighlightIndex = nil
                    }
                }
            }
        }
        .onChange(of: state.browser.addressBarText) { oldValue, newValue in
            addressHighlightIndex = nil
            if isAddressBarFocused && newValue != oldValue {
                let typed = newValue != state.browser.currentURLString &&
                    !newValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                showAddressSuggestions = typed
            } else if newValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                        newValue == state.browser.currentURLString {
                showAddressSuggestions = false
            }
        }
        .confirmationDialog("Clear Browsing History?", isPresented: $confirmClearHistory, titleVisibility: .visible) {
            Button("Clear History", role: .destructive) {
                state.browser.history.clearAll()
                state.showToast("Cleared browsing history")
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes all saved URLs, Most Visited, and Recently Used entries from history.json.")
        }
        .navigationTitle("")
        .toolbar {
            ToolbarItemGroup(placement: .navigation) {
                Button {
                    state.browser.goBack()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 13.5, weight: .medium))
                }
                .disabled(!state.browser.canGoBack)
                .help("Back (⌘[)")

                Button {
                    state.browser.goForward()
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13.5, weight: .medium))
                }
                .disabled(!state.browser.canGoForward)
                .help("Forward (⌘])")

                Button {
                    if state.browser.isLoading {
                        state.browser.stopLoading()
                    } else {
                        state.browser.reload()
                    }
                } label: {
                    Image(systemName: state.browser.isLoading ? "xmark" : "arrow.clockwise")
                        .font(.system(size: 13.5, weight: .medium))
                }
                .disabled(state.browser.activeTab.isNewTabPage)
                .help(state.browser.isLoading ? "Stop" : "Reload (⌘R)")

                platformMenuButton
            }

            ToolbarItem(placement: .principal) {
                addressBar
                    .frame(minWidth: 260, idealWidth: 540, maxWidth: 780)
            }

            ToolbarItemGroup(placement: .primaryAction) {
                shieldButton

                Button {
                    state.isSidebarVisible = true
                    state.studioTab = .compose
                    Task { await state.extractActivePageContext() }
                } label: {
                    if state.isExtractingContext {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Label("Extract", systemImage: "text.viewfinder")
                            .font(.system(size: 13.5))
                    }
                }
                .disabled(state.browser.activeTab.isNewTabPage)
                .help("Open Studio and extract post/thread context from the active page (⌘⇧E)")

                Button {
                    state.browser.createNewTab(switchToTab: true)
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 14, weight: .medium))
                }
                .help("New Tab (⌘T)")

                Button {
                    state.showSettingsSheet = true
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 14))
                }
                .help("Settings (⌘,)")

                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        state.isSidebarVisible.toggle()
                    }
                } label: {
                    Image(systemName: "sidebar.right")
                        .font(.system(size: 14))
                }
                .help("Toggle Studio Sidebar for full-width browsing (⌘⇧I)")
            }
        }
        .sheet(isPresented: $state.showSettingsSheet) {
            SettingsSheet(state: state)
        }
        .sheet(isPresented: $state.showPlatformManagerSheet) {
            PlatformManagerSheet(state: state)
        }
    }

    private func openAddressSuggestions() {
        hideSuggestionsTask?.cancel()
        showAddressSuggestions = hasUserTypedQuery
    }

    private func dismissAddressSuggestions() {
        hideSuggestionsTask?.cancel()
        showAddressSuggestions = false
        addressHighlightIndex = nil
        isAddressBarFocused = false
    }

    private func moveAddressHighlight(delta: Int) {
        let count = currentSuggestions.count
        guard count > 0 else { return }
        if !showAddressSuggestions {
            showAddressSuggestions = true
        }
        if let idx = addressHighlightIndex {
            let next = idx + delta
            if next < 0 { addressHighlightIndex = nil }
            else if next >= count { addressHighlightIndex = count - 1 }
            else { addressHighlightIndex = next }
        } else {
            addressHighlightIndex = delta > 0 ? 0 : count - 1
        }
    }

    private var platformMenuButton: some View {
        Menu {
            ForEach(state.enabledPlatforms) { platform in
                let isCurrent = !state.browser.activeTab.isNewTabPage && state.selectedPlatformId == platform.id
                Button {
                    state.selectPlatform(platform)
                } label: {
                    Label(
                        isCurrent ? "\(platform.name) (Active)" : platform.name,
                        systemImage: isCurrent ? "checkmark.circle.fill" : platform.symbolName
                    )
                }
            }

            Divider()

            Menu("Open in New Tab") {
                ForEach(state.enabledPlatforms) { platform in
                    Button {
                        state.openPlatformInNewTab(platform)
                    } label: {
                        Label(platform.name, systemImage: platform.symbolName)
                    }
                }
            }

            Divider()

            Button {
                state.showPlatformManagerSheet = true
            } label: {
                Label("Manage Platforms...", systemImage: "square.stack.3d.up")
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: state.activePlatform.symbolName)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(Color(hex: state.activePlatform.accentHex))
                Image(systemName: "chevron.down")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 2)
        }
        .menuIndicator(.hidden)
        .help("Switch Platform (\(state.activePlatform.name))")
    }

    private var addressBar: some View {
        HStack(spacing: 8) {
            Image(systemName: state.browser.currentURLString.hasPrefix("https://") ? "lock.fill" : "magnifyingglass")
                .font(.system(size: 12.5))
                .foregroundStyle(state.browser.currentURLString.hasPrefix("https://") ? .green : .secondary)

            TextField(
                "Enter URL or search...",
                text: Binding(
                    get: { state.browser.addressBarText },
                    set: { state.browser.addressBarText = $0 }
                )
            )
            .textFieldStyle(.plain)
            .font(.system(size: 13.5))
            .focused($isAddressBarFocused)
            .onKeyPress(.downArrow) {
                moveAddressHighlight(delta: 1)
                return .handled
            }
            .onKeyPress(.upArrow) {
                moveAddressHighlight(delta: -1)
                return .handled
            }
            .onKeyPress(.escape) {
                dismissAddressSuggestions()
                return .handled
            }
            .onSubmit {
                if let idx = addressHighlightIndex, currentSuggestions.indices.contains(idx) {
                    let chosen = currentSuggestions[idx].url
                    dismissAddressSuggestions()
                    state.browser.load(urlString: chosen)
                } else {
                    let target = state.browser.addressBarText
                    dismissAddressSuggestions()
                    state.browser.load(urlString: target)
                }
            }

            if !state.browser.addressBarText.isEmpty && isAddressBarFocused {
                Button {
                    state.browser.addressBarText = ""
                    openAddressSuggestions()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            if abs(state.browser.activeTab.pageZoom - 1.0) > 0.01 {
                Button {
                    state.browser.resetZoom()
                } label: {
                    Text("\(Int((state.browser.activeTab.pageZoom * 100).rounded()))%")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.primary.opacity(0.08), in: Capsule())
                }
                .buttonStyle(.plain)
                .help("Reset zoom (⌘0)")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6.5)
        .background(Color(nsColor: .textBackgroundColor).opacity(0.92), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .stroke(isAddressBarFocused ? Color.accentColor.opacity(0.65) : Color.primary.opacity(0.12), lineWidth: 1)
        )
    }

    private var shieldButton: some View {
        let hostAllowed = !state.browser.currentHost.isEmpty && state.browser.isHostAllowlisted(state.browser.currentHost)
        let shieldOn = state.browser.contentBlockerActive && !hostAllowed

        return Button {
            showShieldPopover.toggle()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: shieldOn ? "shield.checkered" : "shield.slash")
                    .font(.system(size: 14))
                    .foregroundStyle(shieldOn ? Color.green : (hostAllowed ? Color.orange : Color.secondary))
                if !state.browser.blockedEvents.isEmpty {
                    Text("\(state.browser.blockedEvents.count)")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.green)
                }
            }
        }
        .help("Ad Accelerator v\(state.browser.adAcceleratorVersion) & Threat Shield")
        .popover(isPresented: $showShieldPopover, arrowEdge: .bottom) {
            AdAcceleratorPopoverView(state: state)
        }
    }
}
