<div align="center">
  <img src="assets/icon.png" alt="TubePlus Icon" width="110" style="border-radius: 24px;" />
  <h1>TubePlus</h1>
  <p><strong>Native SwiftUI + WebKit iOS YouTube client with dual-layer ad blocking, SponsorBlock, automatic Picture-in-Picture, background audio, and persistent Google Sign-In.</strong></p>

  <p>
    <a href="https://github.com/Wacko87/tubeplus-ios/actions/workflows/ci.yml">
      <img src="https://github.com/Wacko87/tubeplus-ios/actions/workflows/ci.yml/badge.svg" alt="iOS CI" />
    </a>
    <img src="https://img.shields.io/badge/Swift-6.0-F05138?logo=swift&logoColor=white" alt="Swift 6.0" />
    <img src="https://img.shields.io/badge/iOS-17.0%2B-0A84FF?logo=apple&logoColor=white" alt="iOS 17.0+" />
    <img src="https://img.shields.io/badge/License-MIT-green.svg" alt="License: MIT" />
  </p>
</div>

---

## Features

| Feature | Implementation |
|---|---|
| **Dual-Layer Ad Blocking** | `WKContentRuleListStore` network/DOM rules + `WKUserScript` JSON player stripping (`adPlacements`, `playerAds`, `adSlots`) and instant skip-button/speed automation. |
| **Background Audio Playback** | `AVAudioSession` (`.playback`, `.moviePlayback`), `UIBackgroundModes: audio`, visibility/blur override, and automatic WebKit pause recovery for uninterrupted music/podcasts. |
| **Automatic Picture-in-Picture** | Native WebKit PiP support with optional auto-PiP when backgrounding the app, plus a one-tap toolbar button. |
| **SponsorBlock Integration** | Actor-based `SponsorBlockService` with bounded FIFO cache, request deduplication, configurable categories, and multi-endpoint fallback (`api.sponsor.ajay.app`, `sponsorblock.inf.re`, `sponsor.ajay.app`). |
| **Persistent Google Sign-In** | Safari mobile `User-Agent` + `WKWebsiteDataStore.default()` cookie persistence so subscriptions, playlists, and watch history stay synced across launches. |
| **Lock Screen, Dynamic Island & CarPlay** | `MPRemoteCommandCenter` + `MPNowPlayingInfoCenter` integration with Play/Pause, **±15s skip**, and **Next Track** remote controls. |
| **Sleep Timer** | Built-in countdown timer (`15`, `30`, `45`, `60` min) with a live toolbar badge that automatically pauses playback when time expires. |
| **Loop & Playback Speed** | Quick-action toggles for single-video **Loop** and playback speed (`1x`, `1.25x`, `1.5x`, `2x`) that persist across videos during the session. |
| **Clipboard & `tubeplus://` Deep Links** | One-tap **Open Copied Link** from clipboard plus custom `tubeplus://` URL scheme support. |
| **Interface Cleanup & Zen Mode** | Live-injected CSS toggles to hide Shorts (with `/shorts/` → `/watch` redirect), comments, and upsell banners, plus a collapsible toolbar for edge-to-edge viewing. |

---

## Preview

<p align="center">
  <img src="assets/screenshot_01.png" alt="TubePlus iOS Preview" width="280" />
</p>

---

## Architecture

Built with **Swift 6** strict concurrency, **MVVM (`@Observable`)**, and **Swift Testing**:

```text
TubePlus/
├── TubePlus/
│   ├── App/           # TubePlusApp (@main, scenePhase PiP) & Info.plist
│   ├── Models/        # SponsorSegment, SponsorCategory, UserSettings
│   ├── Services/      # AdBlockRules, ScriptInjector, SponsorBlockService, AudioSessionManager, YouTubeURLParser
│   ├── ViewModels/    # PlayerViewModel, BridgeMessage (typed JS ↔ Swift bridge)
│   ├── Views/         # MainPlayerView, YouTubeWebView (UIViewRepresentable), SettingsView
│   └── Resources/     # Assets.xcassets (AppIcon, AccentColor)
├── TubePlusTests/     # Swift Testing suite (@Test, #expect, #require)
├── project.yml        # Declarative XcodeGen source of truth
└── .github/workflows/ # Automated iOS CI build & unit tests
```

---

## Project Setup & Build

`project.yml` is the **declarative source of truth** for this Xcode project. After any structural or target change, regenerate `TubePlus.xcodeproj` with [XcodeGen](https://github.com/yonaskolb/XcodeGen):

```bash
xcodegen generate
```

### Run Unit Tests
```bash
xcodebuild test \
  -project TubePlus.xcodeproj \
  -scheme TubePlus \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' \
  CODE_SIGNING_ALLOWED=NO
```

### Sideloading / Personal Device Install
1. Open `TubePlus.xcodeproj` in Xcode.
2. Select your Apple ID / Personal Team under **Signing & Capabilities**.
3. Build & run directly on your iPhone/iPad, or export an `.ipa` for **SideStore / AltStore**.

---

## Privacy & License

- **Zero telemetry:** No analytics, tracking SDKs, or developer-operated servers. See [PrivacyPolicy.md](PrivacyPolicy.md).
- **License:** Released under the [MIT License](LICENSE).
