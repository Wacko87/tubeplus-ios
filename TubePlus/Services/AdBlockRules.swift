import Foundation
import WebKit

/// Provides WebKit Content Blocking JSON rules for YouTube ad networks and ad DOM containers.
enum AdBlockRules: Sendable {
    static let ruleListIdentifier = "es.wacko87.tubeplus.adblock.rules"

    /// JSON array conforming to Apple's Safari/WebKit Content Blocker specification.
    static let contentBlockingJSON: String = """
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
        "trigger": { "url-filter": ".*youtube\\\\.com/pagead/.*" },
        "action": { "type": "block" }
      },
      {
        "trigger": { "url-filter": ".*youtube\\\\.com/ptracking.*" },
        "action": { "type": "block" }
      },
      {
        "trigger": { "url-filter": ".*youtube\\\\.com/get_midroll_info.*" },
        "action": { "type": "block" }
      },
      {
        "trigger": { "url-filter": ".*youtube\\\\.com/youtubei/v1/log_event.*" },
        "action": { "type": "block" }
      },
      {
        "trigger": { "url-filter": ".*googlevideo\\\\.com/initplayback.*&oad=.*" },
        "action": { "type": "block" }
      },
      {
        "trigger": { "url-filter": ".*googlevideo\\\\.com/initplayback.*\\\\?oad=.*" },
        "action": { "type": "block" }
      },
      {
        "trigger": { "url-filter": ".*youtube\\\\.com.*" },
        "action": {
          "type": "css-display-none",
          "selector": "ytm-promoted-sparkles-web-renderer, ytm-promoted-video-renderer, ytm-companion-slot-renderer, ytm-statement-banner-renderer, ytm-in-feed-ad-layout-renderer, ytd-ad-slot-renderer, #player-ads, .ytp-ad-module, .ytp-ad-overlay-container, .ad-created-by-adsense, ytm-mealbar-promo-renderer"
        }
      }
    ]
    """

    /// Looks up an already-compiled rule list first, compiling from JSON only if missing.
    @MainActor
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
}
