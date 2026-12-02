# TubePlus

A native SwiftUI + WebKit iOS wrapper for YouTube designed for personal sideloading via Xcode.

## Features
- **Ad Blocking:** Dual-layer ad blocking using `WKContentRuleList` network/DOM rules plus runtime player response filtering.
- **Background Audio:** Continues audio playback when the app is backgrounded or the screen is locked (`AVAudioSession` + visibility API override).
- **Automatic Picture-in-Picture:** Supports manual PiP and automatic PiP transition when leaving the app while a video is playing.
- **SponsorBlock Integration:** Automatically fetches community sponsor segments from `sponsor.ajay.app` and skips them seamlessly.
- **Clean UI:** Optional toggles to hide Shorts, comments, and "Open in App" / Premium upsell banners.

## Project Setup (Source of Truth)
`project.yml` is the declarative **source of truth** for this Xcode project. Always regenerate `TubePlus.xcodeproj` after modifying `project.yml`:

```bash
xcodegen generate
```

## Build & Test
```bash
xcodebuild test \
  -project TubePlus.xcodeproj \
  -scheme TubePlus \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' \
  CODE_SIGNING_ALLOWED=NO
```
