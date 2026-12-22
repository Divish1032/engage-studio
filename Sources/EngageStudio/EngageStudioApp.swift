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
                .frame(minWidth: 960, minHeight: 620)
        }
        .defaultSize(width: 1320, height: 840)
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button("Settings...") {
                    state.showSettingsSheet = true
                }
                .keyboardShortcut(",", modifiers: .command)
            }

            CommandMenu("Studio") {
                Button("Extract Page Context") {
                    Task { await state.extractActivePageContext() }
                }
                .keyboardShortcut("e", modifiers: [.command, .shift])

                Button("Reload Page") {
                    state.browser.reload()
                }
                .keyboardShortcut("r", modifiers: .command)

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
