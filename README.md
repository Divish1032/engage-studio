# Engage Studio

[![CI](https://github.com/Divish1032/engage-studio/actions/workflows/ci.yml/badge.svg)](https://github.com/Divish1032/engage-studio/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-black.svg)](#requirements)
[![Swift 6](https://img.shields.io/badge/Swift-6.0%2B-F05138.svg)](#requirements)

A fast, private, native macOS **SwiftUI + WKWebView** browser paired with a thread-aware **AI Writing Studio** — built with **zero external Swift dependencies**.

Browse normally in a clean 2-row tabbed browser (with fullscreen video, built-in ad/tracker/popup protection, local history, and session restore), then toggle open the **Studio** sidebar whenever you want to extract a nested comment thread, pick a specific comment on the page, brainstorm new post topics for a channel, and draft human-sounding replies or posts via your local `agy` CLI.

---

## Key Features

### Native macOS Tabbed Browser
- **Compact 2-row chrome**: Unified toolbar (Back/Forward/Reload, Platform switcher menu, URL/search bar, Ad Shield, Extract, `+`, Settings, Studio toggle) + clean tab bar.
- **Full everyday browsing**: Multi-tab sessions with preserved state, HTML5 fullscreen video, AirPlay, Find in Page (`⌘F`), zoom (`⌘+`/`⌘-`/`⌘0`), file downloads with risky-extension warnings, session tab restore (or clean New Tab on fresh launch), and Studio sidebar collapsed by default.
- **Local history & autocomplete**: Live-filtered URL/history suggestions while typing (never intruding before you type), plus a New Tab start page featuring **Most Visited** and **Recently Used** sections.
- **Built-in Ad Accelerator & Threat Shield**: Zero-dependency native `WKContentRuleList` (83,797 compiled WebKit rules from HaGeZi ads + popups lists), 253,174 threat/popup domains checked in `ThreatGuard`, 13,032 cosmetic selectors, Apple Safe Browsing warnings, per-site pause controls, site-compatibility rules, and video ad assist (`2×`–`20×` / auto-skip).

### Thread-Aware AI Writing Studio
- **Nested Comment Thread Extraction**: Extracts full nested comment trees (`depth`, `parentId`, `author`, `OP` badge, score, timestamp) on **Reddit** (new `shreddit` & `old.reddit.com`), **Hacker News**, **X / Twitter**, **GitHub**, **LinkedIn**, and custom/generic sites.
- **Pick Comment Directly on the Page** (`⌘⇧K`): Hover any nested comment right inside the webpage and click once to lock onto that exact comment and its full ancestor chain (`Original Post → Root Comment → Parent → Target Comment`), or browse/search the interactive **Comment Tree** in the sidebar.
- **Smart New Post Studio**:
  - Choose a post basis: **This Channel** (reads subreddit/repo description, rules, and recent feed posts to match the community vibe), **Open Post** (draft a fresh standalone post inspired by an open post or any post picked from the feed), or **From Scratch**.
  - **Topic & Format Selector**: Pick a post format (`Discussion`, `Question`, `Experience`, `Hot Take`, `Show & Tell`, `Tips / Breakdown`) or click **Suggest Topics** to generate 5 concrete, community-tuned post ideas.
- **Human-First Drafting Pipeline**:
  - Multi-select tones, 3 built-in personas (`Everyday Redditor`, `Dry Tech Insider`, `Punchy Storyteller`), optional steering prompt, **2-Pass Humanize**, automatic AI-artifact scrubbing (em-dashes, curly quotes, meta-chatter), and a live `0–100` **Humanity Score** with telltale breakdown.
  - Generates 3 distinct angles (`Direct`, `Conversational`, `Punchy`), supports **Insert into Page** (target-comment & title+body aware, with clipboard fallback), and saves drafts to a searchable **Drafts Library**.
- **Custom Platform Manager**: Edit guidelines, CSS selectors, or custom JS extractors for built-in or user-added sites.

---

## Requirements

- **macOS 14.0 (Sonoma)** or newer (Apple Silicon or Intel)
- **Xcode 16+ / Swift 6.0+** (`swift --version`)
- **Python 3** (standard macOS/Xcode toolchain — used only by `Scripts/build_wk_rules.py` during bundling)
- **For AI drafting (optional for pure browsing)**: the local `agy` CLI installed and signed in.
  - Auto-detected at `/Applications/Gemini.app/Contents/Helpers/agy`, `/Applications/Antigravity.app/Contents/Helpers/agy`, Homebrew paths, or `$PATH`.
  - Can be overridden anytime in **Settings (`⌘,`)**.

---

## Quick Start & Installation

### 1. Clone the repository
```bash
git clone https://github.com/Divish1032/engage-studio.git
cd engage-studio
```

### 2. Build and run directly
```bash
chmod +x Scripts/build_app.sh Scripts/install_app.sh Scripts/build_wk_rules.py
./Scripts/build_app.sh release
open "build/Engage Studio.app"
```

### 3. Install to `/Applications` (optional)
```bash
./Scripts/install_app.sh
open "/Applications/Engage Studio.app"
```

> **Note on ad-hoc signing**: `Scripts/build_app.sh` ad-hoc codesigns `Engage Studio.app` (`codesign --force --deep --sign -`) so `WKWebView` persistent storage and notifications work cleanly on your Mac without needing a paid Apple Developer certificate.

---

## How to Use

### Replying to a Nested Comment Thread
1. Browse to any Reddit, Hacker News, X, or GitHub thread.
2. Click **Extract** (`⌘⇧E`) in the top bar or press **`⌘⇧K`** (**Pick Comment on Page**).
3. Either **click any comment directly on the page** or select one inside the **Comment Tree** in the Studio sidebar.
   - Engage Studio highlights the comment on the page and displays the full **Root → Parent → Target** breadcrumb chain sent to the model.
4. Choose a Persona, Tones, and optional Steering Prompt, then press **`⌘Return`** to generate `Direct`, `Conversational`, and `Punchy` replies.
5. Click **Insert** to populate the active reply box (or auto-copy to clipboard), **Copy**, or **Save**.

### Drafting a New Post from a Channel or Post
1. Open a subreddit/channel feed (e.g. `r/macapps`), a GitHub repo, or an existing post.
2. Open Studio (`⌘⇧I`), switch to **New Post**, and choose **This Channel**, **Open Post**, or **From Scratch**.
3. Click **Read Channel / Page** (or **Pick Post on Page** to select any post from the feed).
4. Optionally click **Suggest Topics** to generate 5 community-fit ideas, pick a post format, and press **`⌘Return`**.

### Keyboard Shortcuts

| Shortcut | Action |
| :--- | :--- |
| `⌘T` / `⌘W` / `⌘⇧T` | New Tab / Close Tab / Reopen Closed Tab |
| `⌘L` / `⌘R` / `⌘F` | Focus Address Bar / Reload / Find in Page |
| `⌘[` / `⌘]` | Back / Forward |
| `⌘⇧[` / `⌘⇧]` / `⌘1`–`⌘9` | Previous Tab / Next Tab / Jump to Tab |
| `⌘+` / `⌘-` / `⌘0` | Zoom In / Zoom Out / Reset Zoom |
| `⌘Y` | Open New Tab with History (Most Visited & Recently Used) |
| `⌘⇧I` | Toggle Studio Sidebar |
| `⌘⇧E` | Open Studio & Extract Active Page Context |
| `⌘⇧K` | Pick Comment Directly on Page |
| `⌘⇧D` / `⌘⇧P` | Show Drafts Library / Manage Platforms |
| `⌘Return` | Generate Drafts |
| `⌘,` | Open Settings |

---

## Local Data & Privacy

All data stays strictly on your Mac — Engage Studio has **no analytics or telemetry**:

- **App data**: `~/Library/Application Support/EngageStudio/`
  - `settings.json` — CLI path, model, effort, humanize & scrubbing defaults
  - `platforms.json` — built-in and custom platform definitions
  - `drafts.json` — saved drafts and alternates
  - `history.json` — local browsing history for autocomplete & New Tab
  - `seen-notifications.json` — notification state
- **WebKit sessions**: `WKWebsiteDataStore.default()` under bundle ID `com.local.EngageStudio` preserves logins and cookies across rebuilds.
- Existing files are loaded non-destructively; if a file fails to decode, a timestamped `.backup-*.json` copy is preserved automatically.

---

## Architecture

```
engage-studio/
├── Package.swift
├── Resources/
│   ├── Info.plist
│   ├── AppIcon.icns
│   └── AdAccelerator/        # Bundled JS engine & HaGeZi/EasyList filters
├── Scripts/
│   ├── build_app.sh          # Compiles Swift binary, WebKit rules, icon, and signs .app
│   ├── build_wk_rules.py     # Builds WKContentRuleList JSON from ads.txt + popups.txt
│   ├── install_app.sh        # Builds and installs Engage Studio.app into /Applications
│   ├── generate_icon.swift   # Generates AppIcon.icns via CoreGraphics/AppKit
│   └── sync_ad_accelerator.sh
├── Sources/EngageStudio/
│   ├── EngageStudioApp.swift
│   ├── Models/               # AppSettings, Platform, Draft, Persona, PageContext, GenerationModels
│   ├── Services/             # DataStore, HistoryStore, AgyClient, DraftGenerator, HumanityScorer, PageScripts, ContentBlocker, NotificationService
│   ├── ViewModels/           # AppState, BrowserController, BrowserTab
│   └── Views/                # MainWorkspaceView, BrowserPaneView, StudioSidebarView, ComposeView, DraftsLibraryView, PlatformManagerSheet, SettingsSheet
└── Tests/EngageStudioTests/  # Unit tests (schema, history, thread extraction, humanity, agy CLI, content blocker)
```

---

## Development & Testing

```bash
# Run all unit tests
swift test

# Optional: test decoding against isolated copies of existing Application Support JSON files
ENGAGE_STUDIO_FIXTURES_DIR=/path/to/copied-fixtures swift test

# Build debug bundle for fast iteration
./Scripts/build_app.sh debug

# Optional: sync newer Ad Accelerator filter/script builds
./Scripts/sync_ad_accelerator.sh /path/to/ad-accelerator/outputs
```

### `agy` CLI Integration Notes
- `AgyClient` always passes `--print=<prompt>` (attached with `=`) so prompts cannot be misparsed as flags.
- Model IDs ending in `-low`, `-medium`, `-high`, `-xhigh`, `-none`, or `-max` already encode reasoning effort; `AgyClient` omits `--effort` automatically for those models to avoid `agy` conflict errors.
- `DraftGenerator` reads `structured_output` first when `--json-schema` is enabled, cleanly handling multi-turn JSON responses.

---

## Contributing & License

Contributions are welcome! Please read [CONTRIBUTING.md](CONTRIBUTING.md) and our [Code of Conduct](CODE_OF_CONDUCT.md) before opening a pull request.

- Licensed under the [MIT License](LICENSE).
- Filter list and bundled asset attributions are listed in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
- For security or privacy reports, see [SECURITY.md](SECURITY.md).
