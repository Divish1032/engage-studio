import AppKit
import SwiftUI
import WebKit

struct WebViewContainer: NSViewRepresentable {
    let webView: WKWebView

    func makeNSView(context: Context) -> WKWebView {
        webView
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {
        // State is managed directly by BrowserController.
    }
}

struct BrowserPaneView: View {
    @Bindable var state: AppState
    @FocusState private var isAddressBarFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            platformStrip
            Divider()
            navigationBar
            progressBar
            Divider()
            ZStack(alignment: .bottom) {
                WebViewContainer(webView: state.browser.webView)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                if let error = state.browser.lastNavigationError {
                    HStack(spacing: 8) {
                        Image(systemName: "wifi.exclamationmark")
                            .foregroundStyle(.orange)
                        Text(error)
                            .font(.caption)
                            .lineLimit(1)
                        Spacer()
                        Button("Retry") {
                            state.browser.reload()
                        }
                        .controlSize(.small)
                        Button("Dismiss") {
                            state.browser.lastNavigationError = nil
                        }
                        .buttonStyle(.plain)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.orange.opacity(0.35)))
                    .padding(12)
                }
            }
        }
    }

    private var platformStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(state.enabledPlatforms) { platform in
                    let isSelected = state.selectedPlatformId == platform.id
                    let accent = Color(hex: platform.accentHex)
                    Button {
                        state.selectPlatform(platform)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: platform.symbolName)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(isSelected ? .white : accent)
                            Text(platform.name)
                                .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                                .foregroundStyle(isSelected ? .white : .primary)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            Capsule()
                                .fill(isSelected ? accent : Color.primary.opacity(0.05))
                        )
                        .overlay(
                            Capsule()
                                .stroke(isSelected ? accent.opacity(0.8) : Color.primary.opacity(0.08), lineWidth: 0.75)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var navigationBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 2) {
                Button {
                    state.browser.goBack()
                } label: {
                    Image(systemName: "chevron.left")
                        .frame(width: 24, height: 24)
                }
                .disabled(!state.browser.canGoBack)
                .help("Back")

                Button {
                    state.browser.goForward()
                } label: {
                    Image(systemName: "chevron.right")
                        .frame(width: 24, height: 24)
                }
                .disabled(!state.browser.canGoForward)
                .help("Forward")

                Button {
                    if state.browser.isLoading {
                        state.browser.stopLoading()
                    } else {
                        state.browser.reload()
                    }
                } label: {
                    Image(systemName: state.browser.isLoading ? "xmark" : "arrow.clockwise")
                        .frame(width: 24, height: 24)
                }
                .help(state.browser.isLoading ? "Stop" : "Reload")
            }
            .buttonStyle(.borderless)

            HStack(spacing: 6) {
                Image(systemName: state.browser.currentURLString.hasPrefix("https://") ? "lock.fill" : "globe")
                    .font(.system(size: 11))
                    .foregroundStyle(state.browser.currentURLString.hasPrefix("https://") ? .green : .secondary)

                TextField(
                    "Enter URL or search...",
                    text: Binding(
                        get: { state.browser.addressBarText },
                        set: { state.browser.addressBarText = $0 }
                    )
                )
                    .textFieldStyle(.plain)
                    .font(.system(size: 12.5))
                    .focused($isAddressBarFocused)
                    .onSubmit {
                        state.browser.load(urlString: state.browser.addressBarText)
                    }

                if !state.browser.addressBarText.isEmpty && isAddressBarFocused {
                    Button {
                        state.browser.addressBarText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(isAddressBarFocused ? Color.accentColor.opacity(0.6) : Color.primary.opacity(0.10), lineWidth: 1)
            )

            Button {
                state.browser.toggleContentBlocker()
                state.showToast(state.browser.contentBlockerActive ? "Ad/tracker blocker enabled" : "Ad/tracker blocker paused")
            } label: {
                Image(systemName: state.browser.contentBlockerActive ? "shield.fill" : "shield.slash")
                    .foregroundStyle(state.browser.contentBlockerActive ? .green : .secondary)
                    .frame(width: 26, height: 24)
            }
            .buttonStyle(.borderless)
            .help(state.browser.contentBlockerActive ? "Ad & tracker blocker active" : "Ad & tracker blocker paused")

            Button {
                Task { await state.extractActivePageContext() }
            } label: {
                HStack(spacing: 4) {
                    if state.isExtractingContext {
                        ProgressView()
                            .controlSize(.mini)
                    } else {
                        Image(systemName: "text.viewfinder")
                    }
                    Text("Extract")
                        .font(.system(size: 12, weight: .medium))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .help("Extract thread/post context from the active page")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var progressBar: some View {
        GeometryReader { geo in
            if state.browser.isLoading {
                Rectangle()
                    .fill(Color(hex: state.activePlatform.accentHex))
                    .frame(width: geo.size.width * max(0.08, state.browser.estimatedProgress), height: 2)
                    .animation(.easeOut(duration: 0.2), value: state.browser.estimatedProgress)
            } else {
                Color.clear
            }
        }
        .frame(height: 2)
    }
}
