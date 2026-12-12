import Foundation
import Testing
@testable import TubePlus

@Suite("YouTube URL Parser Tests")
struct YouTubeURLParserTests {
    @Test(
        "Extracts video ID from supported YouTube URL formats",
        arguments: [
            ("https://m.youtube.com/watch?v=dQw4w9WgXcQ&t=42s", "dQw4w9WgXcQ"),
            ("https://youtu.be/dQw4w9WgXcQ?si=abc", "dQw4w9WgXcQ"),
            ("https://m.youtube.com/shorts/abcdefghijk", "abcdefghijk"),
            ("https://www.youtube.com/embed/abcdefghijk", "abcdefghijk")
        ]
    )
    func extractsVideoID(urlString: String, expectedID: String) throws {
        let url = try #require(URL(string: urlString))
        #expect(YouTubeURLParser.extractVideoID(from: url) == expectedID)
    }

    @Test("Converts Shorts URL to mobile watch URL")
    func shortsURLConversion() throws {
        let url = try #require(URL(string: "https://m.youtube.com/shorts/abcdefghijk"))
        let converted = try #require(YouTubeURLParser.convertShortsToWatchURL(url))
        #expect(converted.absoluteString == "https://m.youtube.com/watch?v=abcdefghijk")
    }

    @Test("Returns nil for non-YouTube URLs")
    func nonYouTubeURL() throws {
        let url = try #require(URL(string: "https://example.com/watch?v=dQw4w9WgXcQ"))
        #expect(YouTubeURLParser.extractVideoID(from: url) == nil)
    }

    @Test("Detects Google and YouTube auth domains")
    func detectsAuthDomains() throws {
        let googleAuth = try #require(URL(string: "https://accounts.google.com/ServiceLogin"))
        let consent = try #require(URL(string: "https://consent.youtube.com/m?continue=https://m.youtube.com"))
        let external = try #require(URL(string: "https://example.com"))

        #expect(YouTubeURLParser.isAuthURL(googleAuth))
        #expect(YouTubeURLParser.isAuthURL(consent))
        #expect(!YouTubeURLParser.isAuthURL(external))
    }

    @Test(
        "Parses incoming tubeplus:// and https:// URLs into watch URLs",
        arguments: [
            "tubeplus://watch?v=dQw4w9WgXcQ",
            "https://youtu.be/dQw4w9WgXcQ",
            "https://m.youtube.com/shorts/dQw4w9WgXcQ"
        ]
    )
    func parsesIncomingURLs(raw: String) throws {
        let url = try #require(URL(string: raw))
        let parsed = try #require(YouTubeURLParser.parseIncomingURL(url))
        #expect(parsed.absoluteString == "https://m.youtube.com/watch?v=dQw4w9WgXcQ")
    }

    @Test(
        "Rejects spoofed substring domains and unsafe schemes",
        arguments: [
            "https://evil-youtube.com/watch?v=dQw4w9WgXcQ",
            "https://youtube.com.attacker.tld/watch?v=dQw4w9WgXcQ",
            "http://m.youtube.com/watch?v=dQw4w9WgXcQ",
            "javascript:alert(1)",
            "file:///etc/passwd",
            "data:text/html,<script>alert(1)</script>"
        ]
    )
    func rejectsSpoofedAndUnsafeURLs(raw: String) throws {
        let url = try #require(URL(string: raw))
        #expect(!YouTubeURLParser.isAllowedWebViewNavigation(url))
        #expect(YouTubeURLParser.extractVideoID(from: url) == nil)
    }

    @Test(
        "Allows official YouTube and Google auth HTTPS domains",
        arguments: [
            "https://m.youtube.com/watch?v=dQw4w9WgXcQ",
            "https://accounts.google.com/ServiceLogin",
            "https://rr1---sn-4g5e6nsz.googlevideo.com/videoplayback",
            "about:blank"
        ]
    )
    func allowsOfficialDomains(raw: String) throws {
        let url = try #require(URL(string: raw))
        #expect(YouTubeURLParser.isAllowedWebViewNavigation(url))
    }
}

@Suite("WebContentController & AdBlock Rules Tests")
struct WebContentControllerTests {
    @Test("Content blocking JSON is valid UTF-8 JSON array")
    func validContentBlockingJSON() throws {
        let data = try #require(WebContentController.contentBlockingJSON.data(using: .utf8))
        let rules = try #require(try JSONSerialization.jsonObject(with: data) as? [[String: Any]])
        #expect(rules.count >= 5)
    }

    @Test("WKContentRuleListStore compiles ad-block rules without errors")
    @MainActor
    func compilesWKContentRuleList() async {
        let ruleList = await WebContentController.compileRuleList()
        #expect(ruleList != nil)
    }

    @Test("CSS-only toggles do not invalidate scriptSignature")
    @MainActor
    func cssTogglesDoNotInvalidateScriptSignature() {
        let suite = UserDefaults(suiteName: "TubePlusTests.WebContentController.\(UUID().uuidString)")!
        let settings = UserSettings(defaults: suite)

        let baseScriptSig = WebContentController.scriptSignature(for: settings)
        let baseCSSSig = WebContentController.cssSignature(for: settings)

        settings.hideShortsEnabled.toggle()
        settings.hideCommentsEnabled.toggle()
        settings.hideOpenAppBannerEnabled.toggle()

        #expect(WebContentController.scriptSignature(for: settings) == baseScriptSig)
        #expect(WebContentController.cssSignature(for: settings) != baseCSSSig)

        settings.adBlockEnabled.toggle()
        #expect(WebContentController.scriptSignature(for: settings) != baseScriptSig)
    }
}

@Suite("SponsorBlock Model & Service Tests")
struct SponsorBlockTests {
    @Test("Decodes SponsorSegment array from API JSON")
    func decodeSponsorSegments() throws {
        let json = """
        [
          {
            "segment": [12.5, 45.0],
            "UUID": "abc-123",
            "category": "sponsor",
            "actionType": "skip",
            "videoDuration": 600.0
          }
        ]
        """
        let data = try #require(json.data(using: .utf8))
        let segments = try JSONDecoder().decode([SponsorSegment].self, from: data)
        let first = try #require(segments.first)
        #expect(first.uuid == "abc-123")
        #expect(first.startTime == 12.5)
        #expect(first.endTime == 45.0)
        #expect(first.duration == 32.5)
        #expect(first.category == .sponsor)
    }

    @Test("Builds valid SponsorBlock API URL with categories")
    func buildSponsorBlockURL() async throws {
        let service = SponsorBlockService()
        let url = try #require(await service.buildURL(videoID: "dQw4w9WgXcQ", categories: ["sponsor", "intro"]))
        #expect(url.absoluteString.contains("videoID=dQw4w9WgXcQ"))
        #expect(url.absoluteString.contains("sponsor"))
    }
}

@Suite("UserSettings Persistence Tests")
@MainActor
struct UserSettingsTests {
    @Test("Persists toggles and SponsorBlock categories in isolated UserDefaults")
    func persistsSettings() throws {
        let suiteName = "es.wacko87.tubeplus.tests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let settings = UserSettings(defaults: defaults)
        #expect(settings.adBlockEnabled)
        #expect(settings.hideShortsEnabled)

        settings.adBlockEnabled = false
        settings.toggleCategory(.outro)

        let reloaded = UserSettings(defaults: defaults)
        #expect(!reloaded.adBlockEnabled)
        #expect(reloaded.enabledSponsorCategories.contains(.outro))
    }
}

@Suite("BridgeMessage Parsing Tests")
struct BridgeMessageTests {
    @Test("Parses urlChanged, sponsorSkipped, and adBlocked messages")
    func parsesValidMessages() throws {
        let expectedURL = try #require(URL(string: "https://m.youtube.com/watch?v=dQw4w9WgXcQ"))
        let urlMsg = BridgeMessage(rawBody: [
            "type": "urlChanged",
            "payload": ["url": expectedURL.absoluteString]
        ])
        #expect(urlMsg == .urlChanged(expectedURL))

        let sponsorMsg = BridgeMessage(rawBody: [
            "type": "sponsorSkipped",
            "payload": ["category": "Sponsor", "duration": 25]
        ])
        #expect(sponsorMsg == .sponsorSkipped(category: "Sponsor", duration: 25))

        let adMsg = BridgeMessage(rawBody: ["type": "adBlocked", "payload": [:]])
        #expect(adMsg == .adBlocked)

        let endedMsg = BridgeMessage(rawBody: ["type": "videoEnded", "payload": [:]])
        #expect(endedMsg == .videoEnded)

        #expect(BridgeMessage(rawBody: ["type": "unknown"]) == nil)
    }
}

@Suite("PlayerViewModel Controls Tests")
@MainActor
struct PlayerViewModelControlsTests {
    @MainActor
    private final class FakeAudioSessionController: AudioSessionControlling {
        var configuredStates: [Bool] = []
        var registeredHandlersCount = 0

        func configure(backgroundEnabled: Bool) {
            configuredStates.append(backgroundEnabled)
        }

        func registerRemoteHandlers(_ handlers: RemoteCommandHandlers) {
            registeredHandlersCount += 1
        }
    }

    @MainActor
    private final class FakeClipboardReader: ClipboardReading {
        var value: String?
        init(_ value: String? = nil) { self.value = value }
        func readString() -> String? { value }
    }

    @MainActor
    private final class FakeWebDataManager: WebDataManaging {
        var cookies: [HTTPCookie] = []
        var deletedCookies: [HTTPCookie] = []
        var clearedAll = false

        func allCookies() async -> [HTTPCookie] { cookies }
        func deleteCookie(_ cookie: HTTPCookie) async { deletedCookies.append(cookie) }
        func clearAllData() async { clearedAll = true }
    }

    private func makeViewModel(
        port: FakeWebPlayerPort = FakeWebPlayerPort(),
        audioSession: FakeAudioSessionController = FakeAudioSessionController(),
        clipboard: FakeClipboardReader = FakeClipboardReader(),
        webData: FakeWebDataManager = FakeWebDataManager()
    ) -> PlayerViewModel {
        let tempURL = URL.temporaryDirectory.appendingPathComponent("playlists-\(UUID().uuidString).json")
        return PlayerViewModel(
            webPlayer: port,
            playlistStore: PlaylistStore(storageURL: tempURL),
            audioSession: audioSession,
            clipboard: clipboard,
            webData: webData
        )
    }

    @Test("Toggles loop, playback speed, and sleep timer state")
    func controlsState() {
        let vm = makeViewModel()
        #expect(!vm.isLoopEnabled)
        vm.toggleLoop()
        #expect(vm.isLoopEnabled)

        vm.setPlaybackSpeed(1.5)
        #expect(vm.playbackSpeed == 1.5)

        vm.setPlaybackSpeed(.nan)
        vm.setPlaybackSpeed(-1.0)
        vm.setPlaybackSpeed(.infinity)
        #expect(vm.playbackSpeed == 1.5)

        vm.seekBy(seconds: .nan)
        vm.seekBy(seconds: .infinity)

        vm.startSleepTimer(minutes: 15)
        #expect(vm.sleepTimerRemainingSeconds == 900)
        vm.cancelSleepTimer()
        #expect(vm.sleepTimerRemainingSeconds == nil)
    }

    @Test("Advances active playlist queue on videoEnded message")
    func advancesPlaylistOnVideoEnded() {
        let vm = makeViewModel()
        let first = SavedVideo(id: "aaaaaaaaaaa", title: "First Video")
        let second = SavedVideo(id: "bbbbbbbbbbb", title: "Second Video")
        let playlist = LocalPlaylist(name: "Queue", videos: [first, second])

        vm.playVideo(first, in: playlist)
        vm.currentVideoID = first.id

        vm.handleBridgeMessage(.videoEnded, settings: UserSettings())
        #expect(vm.statusBannerText == "Next: Second Video")

        vm.currentVideoID = second.id
        #expect(!vm.advancePlaylistIfNeeded())
    }

    @MainActor
    private final class FakeWebPlayerPort: WebPlayerPort {
        var url: URL?
        var canGoBack = false
        var canGoForward = false
        var loadedURLs: [URL] = []
        var loopCalls: [Bool] = []
        var speedCalls: [Double] = []
        var seekCalls: [Double] = []
        var controlCalls: [PlaybackAction] = []
        var enterPiPCalls = 0
        var signedInCalls: [Bool] = []
        var rebindBackgroundCalls = 0
        var backgroundTransitions: [Bool] = []
        var playingValue = false

        func load(_ url: URL) { loadedURLs.append(url); self.url = url }
        func goBack() {}
        func goForward() {}
        func reload() {}
        func setLoop(_ enabled: Bool) { loopCalls.append(enabled) }
        func setPlaybackSpeed(_ speed: Double) { speedCalls.append(speed) }
        func seek(by seconds: Double) { seekCalls.append(seconds) }
        func controlPlayback(_ action: PlaybackAction) { controlCalls.append(action) }
        func nextTrack() {}
        func enterPiP() { enterPiPCalls += 1 }
        func isPlaying() async -> Bool { playingValue }
        func setBackgroundTransition(_ active: Bool) { backgroundTransitions.append(active) }
        func rebindBackgroundAudio() { rebindBackgroundCalls += 1 }
        func setSignedIn(_ signedIn: Bool) { signedInCalls.append(signedIn) }
        func setSponsorSegments(_ segments: [SponsorSegment]) {}
        func applyCSS(settings: UserSettings) {}
        func rebuildUserScriptsAndReload(settings: UserSettings) {}
    }

    @Test("Forwards typed commands through WebPlayerPort and ignores invalid numbers")
    func forwardsCommandsToPort() {
        let port = FakeWebPlayerPort()
        let vm = makeViewModel(port: port)

        vm.toggleLoop()
        vm.setPlaybackSpeed(1.25)
        vm.setPlaybackSpeed(.nan)
        vm.setPlaybackSpeed(-2)
        vm.seekBy(seconds: 15)
        vm.seekBy(seconds: .infinity)
        vm.controlPlayback(.pause)
        vm.togglePiP()

        #expect(port.loopCalls == [true])
        #expect(port.speedCalls == [1.25])
        #expect(port.seekCalls == [15])
        #expect(port.controlCalls == [.pause])
        #expect(port.enterPiPCalls == 1)
    }

    @Test("syncDocumentState re-applies auth, loop, and speed after full page reload")
    func syncDocumentStateReappliesState() {
        let port = FakeWebPlayerPort()
        let vm = makeViewModel(port: port)
        vm.isSignedIn = true
        vm.isLoopEnabled = true
        vm.playbackSpeed = 1.75

        vm.syncDocumentState()

        #expect(port.signedInCalls == [true])
        #expect(port.loopCalls == [true])
        #expect(port.speedCalls == [1.75])
    }

    @Test("handleURLChange redirects Shorts URLs via WebPlayerPort")
    func shortsRedirectUsesPort() throws {
        let port = FakeWebPlayerPort()
        let vm = makeViewModel(port: port)
        let suite = UserDefaults(suiteName: "TubePlusTests.Shorts.\(UUID().uuidString)")!
        let settings = UserSettings(defaults: suite)
        settings.hideShortsEnabled = true

        let shortsURL = try #require(URL(string: "https://m.youtube.com/shorts/dQw4w9WgXcQ"))
        vm.handleURLChange(shortsURL, settings: settings)

        #expect(port.loadedURLs.count == 1)
        #expect(port.loadedURLs.first?.path == "/watch")
        #expect(port.loadedURLs.first?.query?.contains("v=dQw4w9WgXcQ") == true)
    }

    @Test("handleForegroundTransition cancels pending background audio rebind task")
    func foregroundCancelsBackgroundRebindTask() async {
        let port = FakeWebPlayerPort()
        let audio = FakeAudioSessionController()
        let vm = makeViewModel(port: port, audioSession: audio)

        let suite = UserDefaults(suiteName: "TubePlusTests.Bg.\(UUID().uuidString)")!
        let settings = UserSettings(defaults: suite)
        settings.backgroundPlayEnabled = true
        settings.autoPiPEnabled = false

        vm.handleBackgroundTransition(settings: settings)
        vm.handleForegroundTransition()
        try? await Task.sleep(for: .milliseconds(200))

        #expect(audio.configuredStates == [true])
        #expect(port.backgroundTransitions == [false] || port.backgroundTransitions == [true, false])
        #expect(port.rebindBackgroundCalls == 0)
    }

    @Test("openClipboardLink and refreshAuthStatus use injected dependencies")
    func clipboardAndAuthUseInjectedPorts() async throws {
        let port = FakeWebPlayerPort()
        let clipboard = FakeClipboardReader("https://youtu.be/dQw4w9WgXcQ")
        let webData = FakeWebDataManager()
        let cookie = try #require(HTTPCookie(properties: [
            .domain: ".youtube.com",
            .path: "/",
            .name: "SAPISID",
            .value: "demo-token"
        ]))
        webData.cookies = [cookie]

        let vm = makeViewModel(port: port, clipboard: clipboard, webData: webData)
        vm.openClipboardLink()
        await vm.refreshAuthStatus()

        #expect(port.loadedURLs.last?.query?.contains("v=dQw4w9WgXcQ") == true)
        #expect(vm.isSignedIn)
        #expect(port.signedInCalls == [true])

        await vm.signOutGoogle()
        #expect(!vm.isSignedIn)
        #expect(webData.deletedCookies.count == 1)
    }
}

@Suite("SponsorBlock Service Networking Tests")
struct SponsorBlockNetworkingTests {
    @Test("Fetches, caches, and falls back across SponsorBlock endpoints")
    func fetchesAndCachesSegments() async throws {
        final class MockURLProtocol: URLProtocol, @unchecked Sendable {
            nonisolated(unsafe) static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

            override class func canInit(with request: URLRequest) -> Bool { true }
            override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

            override func startLoading() {
                guard let handler = Self.handler else {
                    client?.urlProtocol(self, didFailWithError: URLError(.unknown))
                    return
                }
                do {
                    let (response, data) = try handler(request)
                    client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                    client?.urlProtocol(self, didLoad: data)
                    client?.urlProtocolDidFinishLoading(self)
                } catch {
                    client?.urlProtocol(self, didFailWithError: error)
                }
            }

            override func stopLoading() {}
        }

        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: config)
        let service = SponsorBlockService(session: session)

        var callCount = 0
        MockURLProtocol.handler = { request in
            callCount += 1
            let url = try #require(request.url)
            if url.host == "api.sponsor.ajay.app" {
                let fail = HTTPURLResponse(url: url, statusCode: 503, httpVersion: nil, headerFields: nil)!
                return (fail, Data())
            }
            let payload = """
            [{"segment":[10.0,25.0],"UUID":"seg-1","category":"sponsor","actionType":"skip","videoDuration":120.0}]
            """.data(using: .utf8)!
            let ok = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (ok, payload)
        }

        let first = await service.fetchSegments(for: "dQw4w9WgXcQ", categories: [.sponsor])
        #expect(first.count == 1)
        #expect(first[0].uuid == "seg-1")
        #expect(callCount == 2)

        // Second call should hit cache without making network requests.
        let cached = await service.fetchSegments(for: "dQw4w9WgXcQ", categories: [.sponsor])
        #expect(cached == first)
        #expect(callCount == 2)
    }
}

@Suite("Local Playlist Store Tests")
@MainActor
struct PlaylistStoreTests {
    @Test("Creates, persists, deduplicates, and deletes local playlists and videos")
    func playlistLifecycle() throws {
        let tempFile = FileManager.default.temporaryDirectory
            .appendingPathComponent("tubeplus_playlists_\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tempFile) }

        let store = PlaylistStore(storageURL: tempFile)
        let created = try #require(store.createPlaylist(name: "Música Chill"))
        let video = SavedVideo(id: "dQw4w9WgXcQ", title: "Never Gonna Give You Up - YouTube")
        #expect(video.title == "Never Gonna Give You Up")

        store.addVideo(video, to: created.id)
        store.addVideo(video, to: created.id) // duplicate ignored

        let reloaded = PlaylistStore(storageURL: tempFile)
        #expect(reloaded.playlists.count == 1)
        #expect(reloaded.playlists[0].videos.count == 1)

        reloaded.removeVideo(videoID: video.id, from: created.id)
        #expect(reloaded.playlists[0].videos.isEmpty)

        reloaded.deletePlaylist(id: created.id)
        #expect(reloaded.playlists.isEmpty)
    }
}
