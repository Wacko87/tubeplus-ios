import Foundation
import WebKit

/// Single deep module owning WebKit Content Blocking rules, WKUserScript lifecycle, and live CSS sync.
@MainActor
enum WebContentController {
    nonisolated static let ruleListIdentifier =
        "\(Bundle.main.bundleIdentifier ?? "com.example.tubeplus").adblock.rules.v3"

    /// Single source of truth for YouTube ad-container CSS selectors (shared by Content Blocker and live CSS).
    nonisolated static let adSelectors: [String] = [
        "ytm-promoted-sparkles-web-renderer",
        "ytm-promoted-video-renderer",
        "ytm-companion-slot-renderer",
        "ytm-statement-banner-renderer",
        "ytm-in-feed-ad-layout-renderer",
        "ytd-ad-slot-renderer",
        "#player-ads",
        ".ytp-ad-module",
        ".ytp-ad-overlay-container",
        ".ad-created-by-adsense",
        "ytm-mealbar-promo-renderer"
    ]

    /// JSON array conforming to Apple's Safari/WebKit Content Blocker specification.
    nonisolated static var contentBlockingJSON: String {
        let joinedSelectors = adSelectors.joined(separator: ", ")
        return """
        [
          {
            "trigger": { "url-filter": ".*doubleclick\\\\.net.*" },
            "action": { "type": "block" }
          },
          {
            "trigger": { "url-filter": ".*googlesyndication\\\\.com.*" },
            "action": { "type": "block" }
          },
          {
            "trigger": { "url-filter": ".*googleadservices\\\\.com.*" },
            "action": { "type": "block" }
          },
          {
            "trigger": { "url-filter": ".*youtube\\\\.com/api/stats/ads.*" },
            "action": { "type": "block" }
          },
          {
            "trigger": { "url-filter": ".*youtube\\\\.com.*" },
            "action": {
              "type": "css-display-none",
              "selector": "\(joinedSelectors)"
            }
          }
        ]
        """
    }

    /// Signature of settings that require rebuilding WKUserScripts + WKContentRuleList and reloading.
    static func scriptSignature(for settings: UserSettings) -> String {
        [
            settings.adBlockEnabled,
            settings.backgroundPlayEnabled,
            settings.sponsorBlockEnabled
        ]
        .map { $0 ? "1" : "0" }
        .joined()
    }

    /// Signature of CSS-only settings that can be applied live without reloading the active video.
    static func cssSignature(for settings: UserSettings) -> String {
        [
            settings.hideShortsEnabled,
            settings.hideCommentsEnabled,
            settings.hideOpenAppBannerEnabled
        ]
        .map { $0 ? "1" : "0" }
        .joined()
    }

    /// Looks up an already-compiled rule list first, compiling from JSON only if missing.
    static func compileRuleList() async -> WKContentRuleList? {
        guard let store = WKContentRuleListStore.default() else { return nil }
        if let existing = try? await store.contentRuleList(forIdentifier: ruleListIdentifier) {
            return existing
        }
        return try? await store.compileContentRuleList(
            forIdentifier: ruleListIdentifier,
            encodedContentRuleList: contentBlockingJSON
        )
    }

    /// Rebuilds both WKUserScripts and WKContentRuleList atomically, then reloads the WebView.
    static func rebuildAndReload(on webView: WKWebView, settings: UserSettings) {
        let controller = webView.configuration.userContentController
        controller.removeAllUserScripts()
        for script in ScriptInjector.buildUserScripts(settings: settings) {
            controller.addUserScript(script)
        }
        controller.removeAllContentRuleLists()

        if settings.adBlockEnabled {
            Task { @MainActor [weak webView] in
                if let ruleList = await compileRuleList() {
                    controller.add(ruleList)
                }
                webView?.reload()
            }
        } else {
            webView.reload()
        }
    }

    /// Applies CSS-only toggles immediately without reloading the page.
    static func applyLiveCSS(on webView: WKWebView, settings: UserSettings) {
        let script = ScriptInjector.liveCSSUpdateScript(settings: settings)
        webView.evaluateJavaScript(script)
    }
}
