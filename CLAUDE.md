# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Build & Run

```bash
# Open in Xcode
open MyMu.xcodeproj

# Build via CLI (simulator)
xcodebuild -project MyMu.xcodeproj -scheme MyMu -destination 'platform=iOS Simulator,name=iPhone 16' build

# Build for device (requires signing identity)
xcodebuild -project MyMu.xcodeproj -scheme MyMu -destination 'generic/platform=iOS' build
```

No test target is configured yet. To run on a physical device, set a Development Team in Xcode → Signing & Capabilities.

## App Info

- **Bundle ID**: `com.jinhyukmok.mymu`
- **Min iOS**: 17.0
- **Swift**: 5.0 / SwiftUI
- **Price**: $0.99

## Architecture

The app uses a singleton `@StateObject` / `@EnvironmentObject` pattern — no external dependency manager.

### Data flow

`Track` is the core model. `LibraryManager` owns the canonical `[Track]` array, persists it to `UserDefaults` as JSON, and rebuilds `albums` / `artists` dictionaries on every mutation. `AudioManager` receives a queue of `Track`s and drives `AVPlayer`. Views observe both managers via `@EnvironmentObject`.

### Managers (singletons)

| Manager | Role |
|---|---|
| `AudioManager` | AVPlayer playback, queue, repeat/shuffle, lock-screen controls (MPRemoteCommandCenter), Now Playing info |
| `LibraryManager` | Source of truth for tracks/albums/artists/playlists, local file scan, UserDefaults persistence |
| `SMBManager` | Stores `SMBServer` configs; actual SMB browsing delegates to iOS Files app (UIDocumentPickerViewController) |
| `WebDAVManager` | Issues PROPFIND/GET HTTP requests; includes `WebDAVXMLParser` (XMLParserDelegate) for multi-status responses |
| `LyricsManager` | Fetches synced (LRC) or plain lyrics from Musixmatch API; in-memory cache keyed by `"\(artist)-\(title)"` |

### Music sources

`MusicSource` enum covers five cases: `.local`, `.smbSynology`, `.smbWindows`, `.webdavSynology`, `.webdavWindows`. SMB servers store configs in `UserDefaults`; the Files app handles actual SMB mounting. WebDAV streams directly via authenticated `URLSession` requests.

### Views

`ContentView` hosts a `TabView` (Library → Playlists → Settings) with a `MiniPlayerView` pinned above the tab bar. Tapping mini-player presents `PlayerView` as a sheet.

`PlayerView` toggles between main player layout and `LyricsView` (quote bubble button) or `VisualView` (waveform button). `VisualView` uses `SpriteKit` (`EDMScene`) with procedural wave paths and floating particles; it falls back to procedural particles if no `.sks` emitter file is present.

### Theme

All colors are defined in `Theme.swift` as `Color` extensions:
- `Color.bgPrimary` → `#111113`
- `Color.bgSecondary` → `#1C1C1E`
- `Color.accentOrange` → `#CC785C`
- `Color.textSecondary` → `#8E8E93`

`TimeInterval.formatted` (also in `Theme.swift`) produces `M:SS` strings for display.

### Lyrics sync

`LyricsManager.fetchLyrics(track:)` calls Musixmatch in this order: search by artist+title → fetch synced LRC subtitle → fall back to plain lyrics with fake timestamps. The API key is stored in `UserDefaults` under `"musixmatch_api_key"` and set from `SettingsView`. `LyricsView` subscribes to `audioManager.currentTime` and calls `lyricsManager.updateCurrentLine(for:)` each tick, then scrolls to the active index via `ScrollViewProxy`.

### Background audio

`Info.plist` declares `UIBackgroundModes: [audio, fetch]`. `AVAudioSession` is set to `.playback` category in `AudioManager.init()`.

### Local network / ATS

`Info.plist` sets `NSAllowsLocalNetworking = true` so HTTP WebDAV to home NAS works without ATS exceptions. External WebDAV connections should use HTTPS (port 443 default).
