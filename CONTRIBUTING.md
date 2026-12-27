# Contributing to Engage Studio

Thank you for considering contributing to **Engage Studio**! This project aims to stay a fast, private, zero-external-dependency native macOS SwiftUI + WebKit browser and writing studio.

## Prerequisites

- **macOS 14.0 (Sonoma)** or newer (Apple Silicon or Intel)
- **Xcode 16+ / Swift 6.0+** command-line tools (`swift --version`)
- **Python 3** (built into macOS / Xcode CLI tools — used only by `Scripts/build_wk_rules.py` at build time)
- Optional for live AI drafting: the `agy` CLI installed and signed in (auto-detected at `/Applications/Gemini.app/Contents/Helpers/agy` or configurable in Settings)

## Development Setup

```bash
git clone https://github.com/<your-username>/engage-studio.git
cd engage-studio

# Run the unit test suite
swift test

# Build a debug .app bundle and launch it
./Scripts/build_app.sh debug
open "build/Engage Studio.app"
```

## Architecture Principles

1. **Zero external Swift dependencies**: Rely only on Apple system frameworks (`SwiftUI`, `AppKit`, `WebKit`, `Foundation`, `UserNotifications`).
2. **Swift 6 strict concurrency**: Keep UI/state types `@MainActor`, value models `Sendable`, and background work cleanly isolated with zero compiler warnings.
3. **Non-destructive user data**: User files live under `~/Library/Application Support/EngageStudio/` (`settings.json`, `platforms.json`, `drafts.json`, `seen-notifications.json`, `history.json`).
   - Any new fields added to persisted models **must** use `decodeIfPresent` with sensible defaults so existing users never lose drafts or settings.
   - Never mutate live user files in unit tests; always test against temporary directories.
4. **Preserve WebKit sessions**: Always keep `WKWebsiteDataStore.default()` and bundle ID `com.local.EngageStudio` unless intentionally coordinating a migration.

## Adding or Improving a Platform Extractor

1. Inspect `Sources/EngageStudio/Models/Platform.swift` (`ExtractorKind` and `builtInPlatforms`).
2. Add or extend DOM extraction in `Sources/EngageStudio/Services/PageScripts.swift`:
   - Populate `pageKind` (`postDetail`, `commentPermalink`, `channelFeed`, or `genericPage`).
   - Extract nested `commentNodes` (`id`, `parentId`, `author`, `body`, `depth`, `score`, `timestamp`, `isOP`, `isFocused`).
   - Extract channel metadata (`communityDescription`, `communityRules`, `feedPosts`) on feed pages.
   - Add matching picker resolution in `startPickerScript` and highlight support in `highlightCommentScript`.
3. Add unit tests in `Tests/EngageStudioTests/`.

## Pull Request Checklist

- [ ] `swift test` passes with zero failures.
- [ ] `./Scripts/build_app.sh release` builds cleanly with zero compiler warnings.
- [ ] New persisted fields are backwards-compatible (`decodeIfPresent`).
- [ ] No hardcoded personal paths, API keys, cookies, or local user data included.
- [ ] README or relevant docs updated if user-facing behavior changed.
