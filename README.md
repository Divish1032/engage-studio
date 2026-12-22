# Engage Studio

Native macOS SwiftUI + WKWebView app for browsing Reddit, Hacker News, X / Twitter, LinkedIn, GitHub, and any website alongside an AI drafting studio powered by the local `agy` CLI.

## App Identity & Data Compatibility

- Bundle ID: `com.local.EngageStudio`
- Executable: `EngageStudio`
- Version: `1.1.0` (`2`)
- Persistent WebKit data store: `WKWebsiteDataStore.default()` (preserves cookies/sessions under `~/Library/WebKit/com.local.EngageStudio/` and `~/Library/HTTPStorages/com.local.EngageStudio.binarycookies`)
- App data directory: `~/Library/Application Support/EngageStudio/`
  - `settings.json`
  - `platforms.json`
  - `drafts.json`
  - `seen-notifications.json`

Existing files are loaded non-destructively (never rewritten on startup unless you make a change). If a file ever fails to decode, a timestamped `.backup-*.json` copy is preserved alongside a UI warning.

## Architecture

- `Sources/EngageStudio/Models/` — `Codable` + `Sendable` schemas matching the existing JSON files (`AppSettings`, `Platform`, `Draft`, `Persona`, `PageContext`, `GenerationModels`).
- `Sources/EngageStudio/Services/`
  - `DataStore.swift` — Atomic JSON persistence, ISO-8601 compatibility, safe backup handling.
  - `AgyClient.swift` — Auto-detection (`/Applications/Gemini.app/Contents/Helpers/agy`, override, Antigravity/Homebrew/`PATH`), model listing, non-interactive print mode execution with JSON schema support.
  - `DraftGenerator.swift` — 1-pass / 2-pass humanize pipeline producing `Direct`, `Conversational`, and `Punchy` variants.
  - `HumanityScorer.swift` — Artifact scrubbing (em-dashes, curly quotes, zero-width chars, meta-chatter) and 0–100 human-likeness scoring.
  - `PageScripts.swift` — Built-in DOM extractors (`reddit`, `hackerNews`, `xTwitter`, `linkedIn`, `github`, `genericWeb` + `customSelectors`/`customExtractorJS`) and framework-safe reply-box injector with clipboard fallback.
  - `ContentBlocker.swift` — Integrates the user's own **Ad Accelerator v0.16.3** extension engine natively into `WKWebView` (zero external libraries): unmodified pure-JS modules (`core.js`, `detector.js`, `sites.js`, `video-actions.js`, `site-compat.js`, `element-rules.js`, `element-picker.js`, `adaptive-core.js`, `adaptive-elements.js`, `content.js`) wrapped in a scoped `const chrome` bridge (no `window.chrome` pollution), `cosmetic.json` (13,032 selectors), HaGeZi `ads.txt` + `popups.txt` (83,795 unique domains compiled into `WKContentRuleList` at build time via `Scripts/build_wk_rules.py`), and `ThreatGuard` loading all 253,174 unique domains including `threats.txt` for instant main-frame/popup blocking.
  - `NotificationService.swift` — `UNUserNotificationCenter` completion notifications.
- `Sources/EngageStudio/ViewModels/` — `@MainActor @Observable` `AppState`, `BrowserTab`, and multi-tab `BrowserController` (Safari UA, fullscreen video, AirPlay, zoom, Find in Page, downloads, Apple Safe Browsing warning, per-site shield allowlist, live video ad assist controls).

## Syncing Ad Accelerator Updates

Whenever you publish a newer build in `/Users/itachi/Documents/Github/chrome-extensions/ad-accelerator/outputs/`:

```bash
./Scripts/sync_ad_accelerator.sh
./Scripts/build_app.sh release
```
- `Sources/EngageStudio/Views/` — `MainWorkspaceView`, `BrowserPaneView`, `StudioSidebarView`, `ComposeView`, `DraftsLibraryView`, `PlatformManagerSheet`, `SettingsSheet`, and shared components.

## Build, Test, and Run

```bash
# Run unit tests
swift test

# Build, generate AppIcon.icns, assemble, and ad-hoc codesign Engage Studio.app
chmod +x Scripts/build_app.sh
./Scripts/build_app.sh release   # or: debug

# Launch
open "build/Engage Studio.app"
```

## `agy` CLI Notes & Quirks

1. Not on default shell `PATH` — auto-detected at `/Applications/Gemini.app/Contents/Helpers/agy` (overridable in Settings).
2. Always invoked with `--print=<prompt>` (attached with `=`). Passing bare `--print` followed by another flag causes `agy` to consume the next flag as the prompt, and `--print -` sends literal `"-"` instead of reading stdin.
3. Model IDs ending in `-low`, `-medium`, `-high`, `-xhigh`, `-none`, or `-max` already encode reasoning effort; passing a mismatched `--effort` fails with exit code `1` (`conflicts with --effort=...`). `AgyClient` omits `--effort` automatically for those models.
4. `agy models` prints spinner frames with `\r` before lines; the parser strips ANSI codes and takes the final segment per line.
5. With `--json-schema`, `agy` may emit `num_turns: 2` and repeat the JSON object inside `response`. `DraftGenerator` reads `structured_output` first, avoiding concatenated JSON parse failures.

To run the optional real-data decode test against isolated copies of your saved JSON files:

```bash
ENGAGE_STUDIO_FIXTURES_DIR=/path/to/copied-fixtures swift test
```
