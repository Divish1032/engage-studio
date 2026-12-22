import SwiftUI

public struct MainWorkspaceView: View {
    @Bindable var state: AppState

    public init(state: AppState) {
        self.state = state
    }

    public var body: some View {
        ZStack(alignment: .bottom) {
            HSplitView {
                BrowserPaneView(state: state)
                    .frame(minWidth: 520, idealWidth: 820)

                if state.isSidebarVisible {
                    StudioSidebarView(state: state)
                        .frame(minWidth: 360, idealWidth: 420, maxWidth: 520)
                }
            }

            if let toast = state.toast {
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
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.2), value: state.toast)
        .toolbar {
            ToolbarItemGroup(placement: .navigation) {
                HStack(spacing: 6) {
                    Image(systemName: state.activePlatform.symbolName)
                        .foregroundStyle(Color(hex: state.activePlatform.accentHex))
                        .font(.system(size: 13, weight: .semibold))
                    Text(state.browser.pageTitle.isEmpty ? "Engage Studio" : state.browser.pageTitle)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                        .frame(maxWidth: 280, alignment: .leading)
                }
            }

            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    state.browser.createNewTab(switchToTab: true)
                } label: {
                    Label("New Tab", systemImage: "plus.square")
                }
                .help("New Tab (⌘T)")

                Button {
                    state.showPlatformManagerSheet = true
                } label: {
                    Label("Platforms", systemImage: "square.stack.3d.up")
                }
                .help("Manage platforms, selectors, and guidelines")

                Button {
                    state.showSettingsSheet = true
                } label: {
                    Label("Settings", systemImage: "gearshape")
                }
                .help("Settings (⌘,)")

                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        state.isSidebarVisible.toggle()
                    }
                } label: {
                    Label("Studio", systemImage: "sidebar.right")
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
}
