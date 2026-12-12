import Foundation
import WebKit

/// Strongly typed messages sent from injected JavaScript to Swift.
enum BridgeMessage: Sendable, Equatable {
    case urlChanged(URL)
    case sponsorSkipped(category: String, duration: Int)
    case adBlocked
    case openSaveToPlaylist
    case videoEnded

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
        case "videoEnded":
            self = .videoEnded
        default:
            return nil
        }
    }
}

/// Seam for reading clipboard URLs without touching UIPasteboard directly in tests.
@MainActor
protocol ClipboardReading: AnyObject {
    func readString() -> String?
}

@MainActor
final class SystemClipboardReader: ClipboardReading {
    func readString() -> String? {
        UIPasteboard.general.string
    }
}

/// Seam for inspecting and clearing WebKit cookies/cache without touching WKWebsiteDataStore.default() in tests.
@MainActor
protocol WebDataManaging: AnyObject {
    func allCookies() async -> [HTTPCookie]
    func deleteCookie(_ cookie: HTTPCookie) async
    func clearAllData() async
}

@MainActor
final class WKWebsiteDataStoreAdapter: WebDataManaging {
    func allCookies() async -> [HTTPCookie] {
        await WKWebsiteDataStore.default().httpCookieStore.allCookies()
    }

    func deleteCookie(_ cookie: HTTPCookie) async {
        await WKWebsiteDataStore.default().httpCookieStore.deleteCookie(cookie)
    }

    func clearAllData() async {
        let dataStore = WKWebsiteDataStore.default()
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        await dataStore.removeData(ofTypes: types, modifiedSince: .distantPast)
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

    let playlistStore: PlaylistStore
    var webPlayer: (any WebPlayerPort)?

    private let sponsorBlockService: SponsorBlockService
    private let audioSession: any AudioSessionControlling
    private let clipboard: any ClipboardReading
    private let webData: any WebDataManaging
    private var currentSegments: [SponsorSegment] = []
    private var bannerDismissTask: Task<Void, Never>?
    private var segmentFetchTask: Task<Void, Never>?
    private var sleepTimerTask: Task<Void, Never>?
    private var backgroundRebindTask: Task<Void, Never>?

    func attach(webView: WKWebView) {
        self.webPlayer = WKWebPlayerBridge(webView: webView)
    }

    init(
        webPlayer: (any WebPlayerPort)? = nil,
        playlistStore: PlaylistStore = PlaylistStore(),
        sponsorBlockService: SponsorBlockService = SponsorBlockService(),
        audioSession: any AudioSessionControlling = AudioSessionManager(),
        clipboard: any ClipboardReading = SystemClipboardReader(),
        webData: any WebDataManaging = WKWebsiteDataStoreAdapter()
    ) {
        self.webPlayer = webPlayer
        self.playlistStore = playlistStore
        self.sponsorBlockService = sponsorBlockService
        self.audioSession = audioSession
        self.clipboard = clipboard
        self.webData = webData

        audioSession.registerRemoteHandlers(
            RemoteCommandHandlers(
                onPlay: { [weak self] in self?.controlPlayback(.play) },
                onPause: { [weak self] in self?.controlPlayback(.pause) },
                onTogglePlayPause: { [weak self] in self?.controlPlayback(.toggle) },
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
            webPlayer?.load(watchURL)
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
        case .videoEnded:
            advancePlaylistIfNeeded()
        }
    }

    func goBack() {
        webPlayer?.goBack()
    }

    func goForward() {
        webPlayer?.goForward()
    }

    func reload() {
        webPlayer?.reload()
    }

    func goHome() {
        webPlayer?.load(YouTubeURLParser.homeURL)
    }

    func openGoogleSignIn() {
        webPlayer?.load(YouTubeURLParser.googleSignInURL)
    }

    func openExternalURL(_ url: URL) {
        if let target = YouTubeURLParser.parseIncomingURL(url) {
            webPlayer?.load(target)
        }
    }

    func openClipboardLink() {
        guard let raw = clipboard.readString()?.trimmingCharacters(in: .whitespacesAndNewlines),
              let url = URL(string: raw),
              let target = YouTubeURLParser.parseIncomingURL(url) else {
            showStatusBanner("No YouTube link in clipboard")
            return
        }
        webPlayer?.load(target)
        showStatusBanner("Opening copied video")
    }

    func toggleLoop() {
        isLoopEnabled.toggle()
        webPlayer?.setLoop(isLoopEnabled)
        showStatusBanner(isLoopEnabled ? "Loop enabled" : "Loop disabled")
    }

    func setPlaybackSpeed(_ speed: Double) {
        guard speed.isFinite, speed > 0 else { return }
        playbackSpeed = speed
        webPlayer?.setPlaybackSpeed(speed)
        showStatusBanner("Speed \(String(format: "%.2g", speed))x")
    }

    func seekBy(seconds: Double) {
        guard seconds.isFinite else { return }
        webPlayer?.seek(by: seconds)
    }

    func nextTrack() {
        if advancePlaylistIfNeeded() {
            return
        }
        webPlayer?.nextTrack()
    }

    @discardableResult
    func advancePlaylistIfNeeded() -> Bool {
        guard !activePlaylistQueue.isEmpty,
              let currentID = currentVideoID,
              let idx = activePlaylistQueue.firstIndex(where: { $0.id == currentID }) else {
            return false
        }
        let nextIndex = idx + 1
        guard nextIndex < activePlaylistQueue.count else {
            return false
        }
        let nextVideo = activePlaylistQueue[nextIndex]
        if let nextURL = nextVideo.watchURL {
            webPlayer?.load(nextURL)
        }
        showStatusBanner("Next: \(nextVideo.title)")
        return true
    }

    func playVideo(_ video: SavedVideo, in playlist: LocalPlaylist? = nil) {
        activePlaylistQueue = playlist?.videos ?? []
        guard let url = video.watchURL else { return }
        webPlayer?.load(url)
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

    func controlPlayback(_ action: PlaybackAction) {
        webPlayer?.controlPlayback(action)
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
            controlPlayback(.pause)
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
        let cookies = await webData.allCookies()
        let sessionCookieNames: Set<String> = ["SID", "SAPISID", "__Secure-3PSID", "__Secure-1PSID"]
        isSignedIn = cookies.contains { cookie in
            isGoogleOrYouTubeCookie(cookie) && sessionCookieNames.contains(cookie.name) && !cookie.value.isEmpty
        }
        webPlayer?.setSignedIn(isSignedIn)
    }

    /// Re-applies Swift-owned playback and auth state after a full main-frame document load.
    func syncDocumentState() {
        webPlayer?.setSignedIn(isSignedIn)
        webPlayer?.setLoop(isLoopEnabled)
        webPlayer?.setPlaybackSpeed(playbackSpeed)
        reinjectCurrentSegmentsIfNeeded()
    }

    func signOutGoogle() async {
        let cookies = await webData.allCookies()
        for cookie in cookies where isGoogleOrYouTubeCookie(cookie) {
            await webData.deleteCookie(cookie)
        }
        isSignedIn = false
        webPlayer?.setSignedIn(false)
        webPlayer?.load(YouTubeURLParser.homeURL)
        showStatusBanner("Signed out")
    }

    private func isGoogleOrYouTubeCookie(_ cookie: HTTPCookie) -> Bool {
        let domain = cookie.domain.lowercased()
        return YouTubeURLParser.isDomain(domain, matching: "youtube.com")
            || YouTubeURLParser.isDomain(domain, matching: "google.com")
    }

    func togglePiP() {
        webPlayer?.enterPiP()
    }

    func setBackgroundPlayEnabled(_ enabled: Bool) {
        audioSession.configure(backgroundEnabled: enabled)
    }

    func prepareForBackground(settings: UserSettings) {
        guard settings.backgroundPlayEnabled else { return }
        webPlayer?.setBackgroundTransition(true)
    }

    func handleForegroundTransition() {
        backgroundRebindTask?.cancel()
        backgroundRebindTask = nil
        webPlayer?.setBackgroundTransition(false)
    }

    func handleBackgroundTransition(settings: UserSettings) {
        guard settings.backgroundPlayEnabled else { return }
        audioSession.configure(backgroundEnabled: true)

        backgroundRebindTask?.cancel()
        guard let webPlayer else { return }
        webPlayer.setBackgroundTransition(true)
        backgroundRebindTask = Task {
            guard !Task.isCancelled else { return }
            if settings.autoPiPEnabled {
                if await webPlayer.isPlaying() {
                    guard !Task.isCancelled else { return }
                    togglePiP()
                }
            } else {
                for delayMs in [80, 250, 600] {
                    try? await Task.sleep(for: .milliseconds(delayMs))
                    guard !Task.isCancelled else { return }
                    webPlayer.rebindBackgroundAudio()
                }
            }
        }
    }

    func applyLiveCSS(settings: UserSettings) {
        webPlayer?.applyCSS(settings: settings)
    }

    func rebuildScriptsAndReload(settings: UserSettings) {
        webPlayer?.rebuildUserScriptsAndReload(settings: settings)
    }

    func clearWebCache() async {
        await webData.clearAllData()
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
        webPlayer?.setSponsorSegments(segments)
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
