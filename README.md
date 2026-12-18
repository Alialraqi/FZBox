# FZBox

FZBox is an iOS app for browsing and watching movies and series, with offline downloads, episode tracking, and a customizable interface.

## Features

**Browsing**
- Home screen with a featured banner and sections provided by the server (for example Latest Movies, Most Watched, Coming Soon).
- Sections are reordered to match the categories you watch most.
- "See all" for every section with infinite scrolling.
- Search across movies and series with debounced input.

**Watching**
- Native system player with fullscreen and Picture-in-Picture.
- Fullscreen fills the screen without black bars, and returning from fullscreen does not reload the video or change the quality.
- Quality selection (Auto, 1080p, 720p, 480p, 360p) from the player and from Settings.
- Arabic or English subtitles (SRT, WebVTT, MicroDVD), shown inside the video, with adjustable size.
- Resume watching from the last position, with an option to turn it off.
- "Up next" card with a countdown at the end of an episode.

**Downloads**
- Download movies and episodes as MP4 files.
- Downloads continue in the background, even after the app is closed.
- Pause, resume, and cancel individual downloads.
- Notifications when a download finishes or fails.
- Saved files play offline and are visible in the Files app.

**Series tracking**
- Follow a series to receive a notification when a new episode is released.
- Checks run when the app opens and in the background, at intervals chosen by iOS.

**Personalization**
- Accent color, background style (dark, AMOLED black, midnight blue).
- Font style (standard, rounded, serif, monospaced) and font size.
- Arabic and English interface, with right-to-left layout for Arabic.

**Connectivity**
- A banner appears when there is no internet connection. Saved downloads remain playable.

## Requirements

- iOS 16.0 or later (font style requires iOS 16.1 or later; on older versions it falls back to the standard font).
- A Mac is not required. Builds run on GitHub Actions with macOS.
- An installation method for unsigned IPA files, such as Sideloadly, AltStore, or TrollStore.

## Project structure

```
FZBox/
├── project.yml                 XcodeGen project definition
├── Info.plist
├── .github/workflows/build.yml CI build that produces FZBox.ipa
└── Sources/
    ├── App.swift               App entry point, root tabs, resume prompt
    ├── Models.swift            Video, Episode, Stream, and decoding helpers
    ├── CinemanaAPI.swift       API client and server groups
    ├── HomeView.swift          Home screen, sections, banner, section grid
    ├── SearchView.swift        Search
    ├── DetailView.swift        Details, seasons, download and follow actions
    ├── PlayerView.swift        Native player, overlay, subtitles, up next
    ├── DownloadManager.swift   Background downloads
    ├── DownloadsView.swift     Downloads list and storage
    ├── SettingsView.swift      Settings
    ├── Personal.swift          Network monitor, taste profile, follows, notifications
    ├── ResumeStore.swift       Watch position storage
    ├── SubtitleParser.swift    SRT, WebVTT, and MicroDVD parsing
    ├── RemoteImage.swift       Image loading with cache
    ├── Localization.swift      Arabic and English strings
    ├── Theme.swift             Colors, fonts, poster views
    └── Assets.xcassets/        App icon
```

## Building

The project is generated from `project.yml` with XcodeGen, so no `.xcodeproj` file is stored in the repository.

1. Put `FZBox.zip` in the repository root.
2. Push to the `main` branch, or run the **Build IPA** workflow manually from the Actions tab.
3. When the run completes, download the `FZBox-ipa` artifact.

The workflow unzips `FZBox.zip`, runs `xcodegen generate`, builds for `iphoneos` without code signing, and packages `FZBox.ipa`.

## Installing

The IPA is unsigned. Sign and install it with a tool such as:

- **Sideloadly** or **AltStore** using a free Apple ID (apps must be refreshed every 7 days).
- **TrollStore** on supported devices.

## Notes

- Background download and follow-check timing is controlled by iOS and may vary between devices.
- Notifications require permission. Enable them in iOS Settings if they do not appear.
- Titles come from the server in English. Arabic titles and descriptions are shown when available and the interface language is Arabic.
- HLS (`.m3u8`) streams can be played but cannot be downloaded yet.
- Content is provided by the third-party service the app connects to. Make sure you have the rights to any content you distribute.

## Developer

- Developer: Jafar Hussien Akab
- Version: 1.0
- TikTok: [@frezcode](https://www.tiktok.com/@frezcode)
