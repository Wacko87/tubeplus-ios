import Foundation
import WebKit

/// Strongly typed messages sent from injected JavaScript to Swift.
enum BridgeMessage: Sendable, Equatable {
    case urlChanged(URL)
    case sponsorSkipped(category: String, duration: Int)
    case adBlocked
    case openSaveToPlaylist

    init?(rawBody: Any) {
        guard let body = rawBody as? [String: Any],
              let type = body["type"] as? String else {
            return nil
        }
        let payload = body["payload"] as? [String: Any] ?? [:]

        switch type {
        case "urlChanged":
            guard let urlString = payload["url"] as? String,
                  let url = URL(string: urlString) else {
                return nil
            }
            self = .urlChanged(url)
        case "sponsorSkipped":
            let category = payload["category"] as? String ?? "sponsor"
            let duration = payload["duration"] as? Int ?? 0
            self = .sponsorSkipped(category: category, duration: duration)
        case "adBlocked":
            self = .adBlocked
        case "openSaveToPlaylist":
            self = .openSaveToPlaylist
        default:
            return nil
        }
    }
}

/// Coordinates WebView navigation, SponsorBlock segment injection, PiP, and playback stats.
@MainActor
@Observable
final class PlayerViewModel {
    var currentURL: URL = YouTubeURLParser.homeURL
    var pageTitle: String = "YouTube"
    var isLoading: Bool = false
    var estimatedProgress: Double = 0
    var canGoBack: Bool = false
    var canGoForward: Bool = false

    var currentVideoID: String?
    var activeSegmentsCount: Int = 0
    var skippedSegmentsCount: Int = 0
    var blockedAdsCount: Int = 0
    var isSignedIn: Bool = false
    var isLoopEnabled: Bool = false
    var playbackSpeed: Double = 1.0
    var sleepTimerRemainingSeconds: Int?
    var activePlaylistQueue: [SavedVideo] = []
    var showingSaveToPlaylist: Bool = false
    var statusBannerText: String?

    let playlistStore = PlaylistStore()
    weak var webView: WKWebView?

    private let sponsorBlockService = SponsorBlockService()
    private var currentSegments: [SponsorSegment] = []
    private var bannerDismissTask: Task<Void, Never>?
    private var segmentFetchTask: Task<Void, Never>?
    private var sleepTimerTask: Task<Void, Never>?

    init() {
        AudioSessionManager.registerRemoteHandlers(
            RemoteCommandHandlers(
                onPlay: { [weak self] in self?.controlPlayback("play") },
                onPause: { [weak self] in self?.controlPlayback("pause") },
                onTogglePlayPause: { [weak self] in self?.controlPlayback("toggle") },
                onSkipForward: { [weak self] seconds in self?.seekBy(seconds: seconds) },
                onSkipBackward: { [weak self] seconds in self?.seekBy(seconds: -seconds) },
                onNextTrack: { [weak self] in self?.nextTrack() }
            )
        )
    }

    func handleURLChange(_ url: URL, settings: UserSettings) {
        currentURL = url

        if settings.hideShortsEnabled,
           let watchURL = YouTubeURLParser.convertShortsToWatchURL(url) {
            webView?.load(URLRequest(url: watchURL))
            return
        }

        let videoID = YouTubeURLParser.extractVideoID(from: url)
        guard videoID != currentVideoID else { return }

        currentVideoID = videoID
        activeSegmentsCount = 0

        if let videoID, settings.sponsorBlockEnabled {
            fetchAndInjectSegments(for: videoID, settings: settings)
        } else {
            injectSegments([])
        }
    }

    func handleTitleChange(_ title: String) {
        guard !title.isEmpty, title != pageTitle else { return }
        pageTitle = title
    }

    func handleBridgeMessage(_ message: BridgeMessage, settings: UserSettings) {
        switch message {
        case let .urlChanged(url):
            handleURLChange(url, settings: settings)
        case let .sponsorSkipped(category, duration):
            skippedSegmentsCount += 1
            showStatusBanner("Skipped \(category) (\(duration)s)")
        case .adBlocked:
            blockedAdsCount += 1
        case .openSaveToPlaylist:
            if currentVideoID != nil {
                showingSaveToPlaylist = true
            } else {
                showStatusBanner("Open a video first")
            }
        }
    }

    func goBack() {
        webView?.goBack()
    }

    func goForward() {
        webView?.goForward()
    }

    func reload() {
        webView?.reload()
    }

    func goHome() {
        webView?.load(URLRequest(url: YouTubeURLParser.homeURL))
    }

    func openGoogleSignIn() {
        webView?.load(URLRequest(url: YouTubeURLParser.googleSignInURL))
    }

    func openExternalURL(_ url: URL) {
        if let target = YouTubeURLParser.parseIncomingURL(url) {
            webView?.load(URLRequest(url: target))
        }
    }

    func openClipboardLink() {
        guard let raw = UIPasteboard.general.string?.trimmingCharacters(in: .whitespacesAndNewlines),
              let url = URL(string: raw),
              let target = YouTubeURLParser.parseIncomingURL(url) else {
            showStatusBanner("No YouTube link in clipboard")
            return
        }
        webView?.load(URLRequest(url: target))
        showStatusBanner("Opening copied video")
    }

    func toggleLoop() {
        isLoopEnabled.toggle()
        webView?.evaluateJavaScript("window.__tubePlusSetLoop && window.__tubePlusSetLoop(\(isLoopEnabled));")
        showStatusBanner(isLoopEnabled ? "Loop enabled" : "Loop disabled")
    }

    func setPlaybackSpeed(_ speed: Double) {
        playbackSpeed = speed
        webView?.evaluateJavaScript("window.__tubePlusSetSpeed && window.__tubePlusSetSpeed(\(speed));")
        showStatusBanner("Speed \(String(format: "%.2g", speed))x")
    }

    func seekBy(seconds: Double) {
        webView?.evaluateJavaScript("window.__tubePlusSeekBy && window.__tubePlusSeekBy(\(seconds));")
    }

    func nextTrack() {
        if !activePlaylistQueue.isEmpty,
           let currentID = currentVideoID,
           let idx = activePlaylistQueue.firstIndex(where: { $0.id == currentID }) {
            let nextIndex = idx + 1
            if nextIndex < activePlaylistQueue.count,
               let nextURL = activePlaylistQueue[nextIndex].watchURL {
                webView?.load(URLRequest(url: nextURL))
                showStatusBanner("Next: \(activePlaylistQueue[nextIndex].title)")
                return
            }
        }
        webView?.evaluateJavaScript("window.__tubePlusNextTrack && window.__tubePlusNextTrack();")
    }

    func playVideo(_ video: SavedVideo, in playlist: LocalPlaylist? = nil) {
        activePlaylistQueue = playlist?.videos ?? []
        guard let url = video.watchURL else { return }
        webView?.load(URLRequest(url: url))
    }

    func saveCurrentVideo(to playlistID: UUID) {
        guard let videoID = currentVideoID else {
            showStatusBanner("Open a video first")
            return
        }
        let video = SavedVideo(id: videoID, title: pageTitle)
        playlistStore.addVideo(video, to: playlistID)
        showStatusBanner("Saved to playlist")
    }

    func controlPlayback(_ action: String) {
        webView?.evaluateJavaScript("window.__tubePlusControl && window.__tubePlusControl('\(action)');")
    }

    func startSleepTimer(minutes: Int) {
        sleepTimerTask?.cancel()
        let totalSeconds = minutes * 60
        sleepTimerRemainingSeconds = totalSeconds
        showStatusBanner("Sleep timer: \(minutes)m")

        sleepTimerTask = Task {
            var remaining = totalSeconds
            while remaining > 0 && !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                remaining -= 1
                sleepTimerRemainingSeconds = remaining
            }
            guard !Task.isCancelled else { return }
            sleepTimerRemainingSeconds = nil
            controlPlayback("pause")
            showStatusBanner("Sleep timer finished")
        }
    }

    func cancelSleepTimer() {
        sleepTimerTask?.cancel()
        sleepTimerTask = nil
        sleepTimerRemainingSeconds = nil
        showStatusBanner("Sleep timer cancelled")
    }

    func refreshAuthStatus() async {
        let cookies = await WKWebsiteDataStore.default().httpCookieStore.allCookies()
        let sessionCookieNames: Set<String> = ["SID", "SAPISID", "__Secure-3PSID", "__Secure-1PSID"]
        isSignedIn = cookies.contains { cookie in
            isGoogleOrYouTubeCookie(cookie) && sessionCookieNames.contains(cookie.name) && !cookie.value.isEmpty
        }
        _ = try? await webView?.evaluateJavaScript("window.__tubePlusIsSignedIn = \(isSignedIn);")
    }

    func signOutGoogle() async {
        let cookieStore = WKWebsiteDataStore.default().httpCookieStore
        let cookies = await cookieStore.allCookies()
        for cookie in cookies where isGoogleOrYouTubeCookie(cookie) {
            await cookieStore.deleteCookie(cookie)
        }
        isSignedIn = false
        webView?.load(URLRequest(url: YouTubeURLParser.homeURL))
        showStatusBanner("Signed out")
    }

    private func isGoogleOrYouTubeCookie(_ cookie: HTTPCookie) -> Bool {
        let domain = cookie.domain.lowercased()
        return YouTubeURLParser.isDomain(domain, matching: "youtube.com")
            || YouTubeURLParser.isDomain(domain, matching: "google.com")
    }

    func togglePiP() {
        webView?.evaluateJavaScript("window.__tubePlusEnterPiP && window.__tubePlusEnterPiP();")
    }

    func prepareForBackground(settings: UserSettings) {
        guard settings.backgroundPlayEnabled else { return }
        webView?.evaluateJavaScript("document.__tubePlusBgTransition = true;")
    }

    func handleForegroundTransition() {
        webView?.evaluateJavaScript("document.__tubePlusBgTransition = false;")
    }

    func handleBackgroundTransition(settings: UserSettings) {
        guard settings.backgroundPlayEnabled else { return }
        AudioSessionManager.configure(backgroundEnabled: true)

        guard let webView else { return }
        Task {
            _ = try? await webView.evaluateJavaScript("document.__tubePlusBgTransition = true;")
            if settings.autoPiPEnabled {
                let result = try? await webView.evaluateJavaScript(
                    "window.__tubePlusIsPlaying && window.__tubePlusIsPlaying();"
                )
                if let isPlaying = result as? Bool, isPlaying {
                    togglePiP()
                }
            } else {
                for delayMs in [80, 250, 600] {
                    try? await Task.sleep(for: .milliseconds(delayMs))
                    _ = try? await webView.evaluateJavaScript(
                        "window.__tubePlusRebindBackgroundAudio && window.__tubePlusRebindBackgroundAudio();"
                    )
                }
            }
        }
    }

    func syncNowPlayingFromWebView() {
        let fallbackTitle = pageTitle
        guard let webView else {
            AudioSessionManager.updateNowPlaying(title: fallbackTitle)
            return
        }
        let js = """
        (function() {
            const v = document.querySelector('video');
            if (!v) return null;
            return {
                duration: isFinite(v.duration) ? v.duration : 0,
                currentTime: isFinite(v.currentTime) ? v.currentTime : 0,
                playing: !v.paused && !v.ended
            };
        })();
        """
        webView.evaluateJavaScript(js) { result, _ in
            Task { @MainActor in
                if let dict = result as? [String: Any] {
                    let duration = dict["duration"] as? Double
                    let currentTime = dict["currentTime"] as? Double
                    let isPlaying = (dict["playing"] as? Bool) ?? true
                    AudioSessionManager.updateNowPlaying(
                        title: fallbackTitle,
                        duration: duration,
                        elapsedTime: currentTime,
                        isPlaying: isPlaying
                    )
                } else {
                    AudioSessionManager.updateNowPlaying(title: fallbackTitle)
                }
            }
        }
    }

    func applyLiveCSS(settings: UserSettings) {
        let script = ScriptInjector.liveCSSUpdateScript(settings: settings)
        webView?.evaluateJavaScript(script)
    }

    func rebuildScriptsAndReload(settings: UserSettings) {
        guard let webView else { return }
        let controller = webView.configuration.userContentController
        controller.removeAllUserScripts()
        for script in ScriptInjector.buildUserScripts(settings: settings) {
            controller.addUserScript(script)
        }
        webView.reload()
    }

    func clearWebCache() async {
        let dataStore = WKWebsiteDataStore.default()
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        await dataStore.removeData(ofTypes: types, modifiedSince: .distantPast)
        await sponsorBlockService.clearCache()
        isSignedIn = false
        showStatusBanner("Cache cleared")
    }

    private func fetchAndInjectSegments(for videoID: String, settings: UserSettings) {
        segmentFetchTask?.cancel()
        let categories = settings.enabledSponsorCategories
        segmentFetchTask = Task {
            let segments = await sponsorBlockService.fetchSegments(
                for: videoID,
                categories: categories
            )
            guard !Task.isCancelled, self.currentVideoID == videoID else { return }
            self.currentSegments = segments
            self.activeSegmentsCount = segments.count
            self.injectSegments(segments)
        }
    }

    func reinjectCurrentSegmentsIfNeeded() {
        guard !currentSegments.isEmpty else { return }
        injectSegments(currentSegments)
    }

    private func injectSegments(_ segments: [SponsorSegment]) {
        if segments.isEmpty {
            currentSegments = []
        }
        guard let webView else { return }
        let payload: [[String: Any]] = segments.map { seg in
            [
                "uuid": seg.uuid,
                "start": seg.startTime,
                "end": seg.endTime,
                "category": seg.category.displayName
            ]
        }
        guard let jsonData = try? JSONSerialization.data(withJSONObject: payload),
              let jsonString = String(data: jsonData, encoding: .utf8) else {
            return
        }
        let js = """
        (function() {
            const segs = \(jsonString);
            window.__tubePlusPendingSegments = segs;
            if (window.__tubePlusSetSegments) {
                window.__tubePlusSetSegments(segs);
                return true;
            }
            return false;
        })();
        """
        Task {
            let result = try? await webView.evaluateJavaScript(js)
            if (result as? Bool) != true, !segments.isEmpty {
                try? await Task.sleep(for: .milliseconds(450))
                _ = try? await webView.evaluateJavaScript(js)
            }
        }
    }

    private func showStatusBanner(_ text: String) {
        bannerDismissTask?.cancel()
        statusBannerText = text
        bannerDismissTask = Task {
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled else { return }
            statusBannerText = nil
        }
    }
}
