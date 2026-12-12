import Foundation
import WebKit

/// Strongly typed playback commands forwarded from Swift to the embedded YouTube player.
enum PlaybackAction: String, Sendable, Equatable {
    case play
    case pause
    case toggle
}

/// Narrow seam isolating PlayerViewModel from WKWebView and raw `__tubePlus*` JS globals.
@MainActor
protocol WebPlayerPort: AnyObject {
    var url: URL? { get }
    var canGoBack: Bool { get }
    var canGoForward: Bool { get }

    func load(_ url: URL)
    func goBack()
    func goForward()
    func reload()

    func setLoop(_ enabled: Bool)
    func setPlaybackSpeed(_ speed: Double)
    func seek(by seconds: Double)
    func controlPlayback(_ action: PlaybackAction)
    func nextTrack()
    func enterPiP()
    func isPlaying() async -> Bool
    func setBackgroundTransition(_ active: Bool)
    func rebindBackgroundAudio()
    func setSignedIn(_ signedIn: Bool)
    func setSponsorSegments(_ segments: [SponsorSegment])
    func applyCSS(settings: UserSettings)
    func rebuildUserScriptsAndReload(settings: UserSettings)
}

/// Production WKWebView adapter implementing `WebPlayerPort`.
@MainActor
final class WKWebPlayerBridge: WebPlayerPort {
    private weak var webView: WKWebView?
    private var segmentInjectTask: Task<Void, Never>?

    init(webView: WKWebView) {
        self.webView = webView
    }

    var url: URL? { webView?.url }
    var canGoBack: Bool { webView?.canGoBack ?? false }
    var canGoForward: Bool { webView?.canGoForward ?? false }

    func load(_ url: URL) {
        webView?.load(URLRequest(url: url))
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

    func setLoop(_ enabled: Bool) {
        webView?.evaluateJavaScript("window.__tubePlusSetLoop && window.__tubePlusSetLoop(\(enabled));")
    }

    func setPlaybackSpeed(_ speed: Double) {
        guard speed.isFinite, speed > 0 else { return }
        webView?.evaluateJavaScript("window.__tubePlusSetSpeed && window.__tubePlusSetSpeed(\(speed));")
    }

    func seek(by seconds: Double) {
        guard seconds.isFinite else { return }
        webView?.evaluateJavaScript("window.__tubePlusSeekBy && window.__tubePlusSeekBy(\(seconds));")
    }

    func controlPlayback(_ action: PlaybackAction) {
        webView?.evaluateJavaScript("window.__tubePlusControl && window.__tubePlusControl('\(action.rawValue)');")
    }

    func nextTrack() {
        webView?.evaluateJavaScript("window.__tubePlusNextTrack && window.__tubePlusNextTrack();")
    }

    func enterPiP() {
        webView?.evaluateJavaScript("window.__tubePlusEnterPiP && window.__tubePlusEnterPiP();")
    }

    func isPlaying() async -> Bool {
        let result = try? await webView?.evaluateJavaScript(
            "window.__tubePlusIsPlaying && window.__tubePlusIsPlaying();"
        )
        return result as? Bool ?? false
    }

    func setBackgroundTransition(_ active: Bool) {
        webView?.evaluateJavaScript("document.__tubePlusBgTransition = \(active);")
    }

    func rebindBackgroundAudio() {
        webView?.evaluateJavaScript(
            "window.__tubePlusRebindBackgroundAudio && window.__tubePlusRebindBackgroundAudio();"
        )
    }

    func setSignedIn(_ signedIn: Bool) {
        webView?.evaluateJavaScript("window.__tubePlusIsSignedIn = \(signedIn);")
    }

    func setSponsorSegments(_ segments: [SponsorSegment]) {
        segmentInjectTask?.cancel()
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
        segmentInjectTask = Task { [weak webView] in
            guard let webView else { return }
            let result = try? await webView.evaluateJavaScript(js)
            if (result as? Bool) != true, !segments.isEmpty, !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(450))
                guard !Task.isCancelled else { return }
                _ = try? await webView.evaluateJavaScript(js)
            }
        }
    }

    func applyCSS(settings: UserSettings) {
        guard let webView else { return }
        WebContentController.applyLiveCSS(on: webView, settings: settings)
    }

    func rebuildUserScriptsAndReload(settings: UserSettings) {
        guard let webView else { return }
        WebContentController.rebuildAndReload(on: webView, settings: settings)
    }
}
