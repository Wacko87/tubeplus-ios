# Privacy Policy for TubePlus

**Last updated:** December 2, 2026

TubePlus is a personal, local-only iOS video browser built for private use.

## Data Collection
TubePlus does **not** collect, store, sell, or transmit any personal data, analytics, crash reports, or browsing history to third-party servers controlled by the developer.

## Network Requests
- **YouTube (`m.youtube.com`):** All video browsing and playback occurs directly between your device and YouTube over HTTPS using Apple's `WKWebView`.
- **SponsorBlock (`sponsor.ajay.app`):** When SponsorBlock is enabled, TubePlus sends only the public YouTube video ID to the community SponsorBlock API to fetch timestamp segments to skip. No user identifiers are sent.

## Local Storage
User preferences (ad-block toggles, SponsorBlock categories, UI preferences) are stored locally on your device using `UserDefaults`. Web cookies and session data are managed solely by `WKWebsiteDataStore` on your device and can be cleared at any time from Settings.
