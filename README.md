# FindIt

A native macOS menu bar app that turns a plain-English description of a file — *"that PDF
invoice from Sarah I got last month"* — into a real Spotlight/file-system query, ranked and
explained by Apple Intelligence entirely **on-device**, with one-click Finder actions on the
results.

Nothing ever leaves your Mac: query parsing and result ranking run through Apple's
`FoundationModels` framework, locally. No API key, no account, no network request, no cost per
search.

## Requirements

- **macOS 26 (Tahoe) or later** — required by Apple's `FoundationModels` framework (Apple
  Intelligence itself shipped earlier, in macOS 15.1, but the on-device developer API only
  arrived in 26).
- **Apple Silicon** (M1 or later) with **Apple Intelligence turned on** in
  *System Settings > Apple Intelligence & Siri*. FindIt's onboarding screen checks this and
  links straight to the right settings pane.
- **Full Xcode 26** installed (not just the Command Line Tools) — `FoundationModels.framework`
  only ships inside the full Xcode app, so `swift build` needs `xcode-select` pointed at
  `/Applications/Xcode.app`. Command Line Tools alone are not enough for this project.

## Project layout

This is a **Swift Package Manager** project, not an `.xcodeproj`. Xcode can open it directly
(`File > Open…` on the folder, or `xed .`) and build/run it with ⌘R, or you can build entirely
from the terminal.

```
Package.swift
Sources/FindIt/
  App/            entry point, AppDelegate (status item, hotkey, panel/window management)
  Models/         StructuredQuery, SearchResult, SearchHistoryItem, AppSettings
  Services/       QueryInterpreter (FoundationModels), OnDeviceAIStatus, SpotlightSearchService,
                  FileSystemFallbackService, HotKeyManager, SearchHistoryStore,
                  PermissionsManager
  ViewModels/     SearchViewModel, SettingsViewModel, OnboardingViewModel
  Views/          SearchView, ResultRowView, SettingsView, OnboardingView
Resources/Info.plist
Scripts/build_app.sh
```

## Build & run

### Option A: Xcode (recommended now that Xcode is required anyway)

Open the folder in Xcode (`xed .` or `File > Open…`), pick the **FindIt** scheme, and press
**⌘R**. Xcode builds, code-signs automatically (using whichever Apple ID/team is set under
Xcode > Settings > Accounts — a free personal team is enough), and runs the app. This is the
simplest way to iterate and to get consistent code-signing without extra setup.

### Option B: Terminal

```sh
swift run
```

Launches FindIt directly from the SPM build — good for quick iteration, but the process isn't a
real `.app` bundle, so macOS Privacy grants (Full Disk Access, Apple Intelligence) can't attach
to it reliably across runs.

### Full app bundle (for a standalone `FindIt.app`)

```sh
./Scripts/build_app.sh          # release build by default
./Scripts/build_app.sh debug    # or a debug build
open build/FindIt.app
```

Compiles with `swift build`, wraps the binary in a proper `FindIt.app` (`Info.plist`,
`LSUIElement` so it's menu-bar-only with no Dock icon), and code-signs it — preferring a real
"Apple Development" identity from Xcode's Accounts settings if one is configured, falling back
to ad-hoc signing otherwise. Either way the identity stays stable across rebuilds, so macOS TCC
doesn't forget the Full Disk Access / Apple Intelligence grants every time you rebuild.

## First launch

1. FindIt shows an onboarding screen checking two things:
   - **Full Disk Access** — needed so Spotlight metadata queries (`NSMetadataQuery`) can see
     files outside your home folder's default-indexed locations.
   - **Apple Intelligence** — needed for the on-device model that powers natural-language
     parsing and ranking.

   Each has its own **Open Settings…** button; the screen polls and dismisses itself once both
   are granted (or click **Continue** to proceed anyway — local-only mode still works without
   either).
2. Click the magnifying-glass icon in the menu bar (or press **⌥ Space**, configurable in
   Settings) to open the search bar.

## Using it

Type a plain-English description and press Return:

> "the folder with my tax stuff from 2023"
> "that PDF invoice from Sarah I got last month"
> "screenshots I took last week"

FindIt runs your phrase through an on-device `LanguageModelSession`, using Swift's `@Generable`
macro to get back a strongly-typed structured query directly (filename keywords, file type
hints, an approximate date range, folder/location hints, sender/app hints, and content
keywords) — no manual JSON parsing, no round trip anywhere. That structured query becomes
`kMDItem*` predicates for an `NSMetadataQuery` (Spotlight); if Spotlight returns nothing
(unindexed volume, disabled indexing), FindIt falls back to a recursive `FileManager` scan of
the same scope. Results are then re-ranked and briefly explained by the same on-device model
("Modified 3 weeks ago, contains 'Sarah' and 'invoice'").

Hover a result for actions — **Quick Look**, **Reveal in Finder**, **Copy Path**, **Open** — or
drag it straight out of the window into Finder or another app.

### Local-only mode

Toggle the lock icon in the search bar (or **Settings > General**) to skip model inference
entirely. Queries then run as plain case-insensitive filename matching over your search scope —
useful for speed, or as a fallback on a Mac where Apple Intelligence isn't enabled.

### Privacy

Everything runs locally, in both modes:

- AI-powered search uses Apple's on-device `FoundationModels` — file metadata (names, paths,
  dates, kinds, sizes) and, only when you opt in per search, short content snippets are given to
  the on-device model, which never leaves your Mac.
- Content-aware search (matching text *inside* files via Spotlight's content index) is opt-in
  per search and controlled by the toggle in **Settings > General**.
- Local-only mode skips model inference altogether.
- There is no account, no API key, and no network dependency anywhere in the app.

### Settings

- **General** — Apple Intelligence status (with a link to enable it if needed), local-only
  mode, content-indexing opt-in
- **Search Scope** — whole disk vs. specific folders
- **Hotkey** — click the shortcut field and press a new key combination; also links to Full
  Disk Access settings

## Known limitations (v1)

- No iCloud/cross-device sync of history or settings — history lives in
  `~/Library/Application Support/FindIt/history.json`.
- No support for searching inside encrypted or password-protected files.
- macOS only, and only on Macs that support Apple Intelligence (Apple Silicon, macOS 26+).
- The Full Disk Access check uses a heuristic (probing whether `TCC.db` is readable) since macOS
  has no public API to query the grant directly.
- Full `SystemLanguageModel.Availability.unavailable` reason coverage is best-effort — FindIt
  handles the documented `.deviceNotEligible` and `.modelNotReady` cases explicitly and falls
  back to a generic "turn on Apple Intelligence in Settings" message for any other reason.
