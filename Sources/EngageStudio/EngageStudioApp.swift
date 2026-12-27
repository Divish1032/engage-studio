import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

@main
struct EngageStudioApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var state = AppState()

    var body: some Scene {
        WindowGroup("Engage Studio") {
            MainWorkspaceView(state: state)
                .frame(minWidth: 900, minHeight: 600)
        }
        .windowToolbarStyle(.unified(showsTitle: false))
        .defaultSize(width: 1360, height: 860)
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button("Settings...") {
                    state.showSettingsSheet = true
                }
                .keyboardShortcut(",", modifiers: .command)
            }

            CommandGroup(replacing: .newItem) {
                Button("New Tab") {
                    state.browser.createNewTab(switchToTab: true)
                }
                .keyboardShortcut("t", modifiers: .command)

                Button("Reopen Closed Tab") {
                    state.browser.reopenClosedTab()
                }
                .keyboardShortcut("t", modifiers: [.command, .shift])

                Divider()

                Button("Close Tab") {
                    state.browser.closeTab(state.browser.activeTabId)
                }
                .keyboardShortcut("w", modifiers: .command)
            }

            CommandMenu("Browser") {
                Button("Focus Address Bar") {
                    state.browser.focusAddressBarToken += 1
                }
                .keyboardShortcut("l", modifiers: .command)

                Button("Show History (New Tab)") {
                    state.browser.createNewTab(switchToTab: true)
                }
                .keyboardShortcut("y", modifiers: .command)

                Button("Reload Page") {
                    state.browser.reload()
                }
                .keyboardShortcut("r", modifiers: .command)

                Button("Back") {
                    state.browser.goBack()
                }
                .keyboardShortcut("[", modifiers: .command)

                Button("Forward") {
                    state.browser.goForward()
                }
                .keyboardShortcut("]", modifiers: .command)

                Divider()

                Button("Find in Page...") {
                    state.browser.triggerFindBar()
                }
                .keyboardShortcut("f", modifiers: .command)

                Button("Zoom In") {
                    state.browser.zoomIn()
                }
                .keyboardShortcut("=", modifiers: .command)

                Button("Zoom Out") {
                    state.browser.zoomOut()
                }
                .keyboardShortcut("-", modifiers: .command)

                Button("Actual Size") {
                    state.browser.resetZoom()
                }
                .keyboardShortcut("0", modifiers: .command)

                Divider()

                Button("Next Tab") {
                    state.browser.selectNextTab()
                }
                .keyboardShortcut("]", modifiers: [.command, .shift])

                Button("Previous Tab") {
                    state.browser.selectPreviousTab()
                }
                .keyboardShortcut("[", modifiers: [.command, .shift])

                ForEach(1...9, id: \.self) { index in
                    Button("Tab \(index)") {
                        state.browser.selectTab(at: index - 1)
                    }
                    .keyboardShortcut(KeyEquivalent(Character("\(index)")), modifiers: .command)
                }
            }

            CommandMenu("Studio") {
                Button("Extract Page Context") {
                    state.isSidebarVisible = true
                    state.studioTab = .compose
                    Task { await state.extractActivePageContext() }
                }
                .keyboardShortcut("e", modifiers: [.command, .shift])

                Button("Pick Comment on Page") {
                    Task { await state.togglePagePicker(mode: "comment") }
                }
                .keyboardShortcut("k", modifiers: [.command, .shift])

                Button("Toggle Studio Sidebar") {
                    state.isSidebarVisible.toggle()
                }
                .keyboardShortcut("i", modifiers: [.command, .shift])

                Divider()

                Button("Manage Platforms...") {
                    state.showPlatformManagerSheet = true
                }
                .keyboardShortcut("p", modifiers: [.command, .shift])

                Button("Show Drafts Library") {
                    state.isSidebarVisible = true
                    state.studioTab = .drafts
                }
                .keyboardShortcut("d", modifiers: [.command, .shift])
            }
        }
    }
}
