import Foundation
import WebKit

/// Generates and updates WKUserScript injections for ad blocking, background play, PiP, SponsorBlock, and UI cleanup.
@MainActor
enum ScriptInjector {
    nonisolated static let bridgeHandlerName = "tubePlusBridge"

    /// Builds the complete document-start and document-end user scripts for the current settings.
    static func buildUserScripts(settings: UserSettings) -> [WKUserScript] {
        var scripts: [WKUserScript] = []

        // 1. Core bridge + navigation observer + PiP helper (main frame only)
        scripts.append(WKUserScript(
            source: coreBridgeScript,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true
        ))

        // 2. Background playback visibility override
        if settings.backgroundPlayEnabled {
            scripts.append(WKUserScript(
                source: backgroundPlaybackScript,
                injectionTime: .atDocumentStart,
                forMainFrameOnly: false
            ))
        }

        // 3. Player JSON ad-stripping + DOM ad-skipper
        if settings.adBlockEnabled {
            scripts.append(WKUserScript(
                source: adBlockPlayerScript,
                injectionTime: .atDocumentStart,
                forMainFrameOnly: false
            ))
        }

        // 4. SponsorBlock runtime skipper
        if settings.sponsorBlockEnabled {
            scripts.append(WKUserScript(
                source: sponsorBlockScript,
                injectionTime: .atDocumentEnd,
                forMainFrameOnly: true
            ))
        }

        // 5. Dynamic CSS cleanup (Shorts, Comments, Upsell banners)
        let css = buildCustomCSS(settings: settings)
        if !css.isEmpty {
            scripts.append(WKUserScript(
                source: cssInjectionScript(css: css),
                injectionTime: .atDocumentEnd,
                forMainFrameOnly: true
            ))
        }

        return scripts
    }

    /// Generates live JS to update CSS rules immediately when settings change without reloading.
    static func liveCSSUpdateScript(settings: UserSettings) -> String {
        let css = buildCustomCSS(settings: settings)
        return cssInjectionScript(css: css)
    }

    static func buildCustomCSS(settings: UserSettings) -> String {
        var rules: [String] = []

        if settings.adBlockEnabled {
            rules.append("""
            ytm-promoted-sparkles-web-renderer,
            ytm-promoted-video-renderer,
            ytm-companion-slot-renderer,
            ytm-statement-banner-renderer,
            ytm-in-feed-ad-layout-renderer,
            ytd-ad-slot-renderer,
            #player-ads,
            .ytp-ad-module,
            .ytp-ad-overlay-container,
            .ad-created-by-adsense,
            ytm-mealbar-promo-renderer {
                display: none !important;
            }
            """)
        }

        if settings.hideShortsEnabled {
            rules.append("""
            ytm-reel-shelf-renderer,
            ytm-rich-section-renderer:has(ytm-reel-item-renderer),
            ytm-pivot-bar-item-renderer:has([aria-label*="Shorts"]),
            ytm-pivot-bar-item-renderer:has(.pivot-shorts),
            a[href^="/shorts/"],
            ytm-video-with-context-renderer:has(a[href^="/shorts/"]) {
                display: none !important;
            }
            """)
        }

        if settings.hideCommentsEnabled {
            rules.append("""
            ytm-comments-entry-point-header-renderer,
            ytm-comment-section-renderer,
            #comments {
                display: none !important;
            }
            """)
        }

        if settings.hideOpenAppBannerEnabled {
            rules.append("""
            ytm-mobile-topbar-renderer .open-app-button,
            .ytm-upsell-dialog-renderer,
            ytm-upsell-dialog-renderer,
            tp-yt-paper-dialog:has(ytm-upsell-dialog-renderer),
            .ytp-paid-content-overlay,
            ytm-promo-banner-renderer {
                display: none !important;
            }
            """)
        }

        return rules.joined(separator: "\n")
    }

    private static func cssInjectionScript(css: String) -> String {
        let escaped = css
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "`", with: "\\`")
            .replacingOccurrences(of: "$", with: "\\$")
        return """
        (function() {
            const styleId = 'tubeplus-custom-css';
            let styleEl = document.getElementById(styleId);
            if (!styleEl) {
                styleEl = document.createElement('style');
                styleEl.id = styleId;
                (document.head || document.documentElement).appendChild(styleEl);
            }
            styleEl.textContent = `\(escaped)`;
        })();
        """
    }

    private static let coreBridgeScript: String = """
    (function() {
        if (window.__tubePlusCoreLoaded) return;
        window.__tubePlusCoreLoaded = true;

        function postMessage(type, payload) {
            try {
                if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.\(bridgeHandlerName)) {
                    window.webkit.messageHandlers.\(bridgeHandlerName).postMessage({
                        type: type,
                        payload: payload || {}
                    });
                }
            } catch (e) {}
        }

        let lastNotifiedURL = '';
        function notifyURLChange() {
            const current = window.location.href;
            if (current !== lastNotifiedURL) {
                lastNotifiedURL = current;
                postMessage('urlChanged', { url: current });
            }
        }

        const origPushState = history.pushState;
        history.pushState = function() {
            const res = origPushState.apply(this, arguments);
            notifyURLChange();
            return res;
        };

        const origReplaceState = history.replaceState;
        history.replaceState = function() {
            const res = origReplaceState.apply(this, arguments);
            notifyURLChange();
            return res;
        };

        window.__tubePlusIsSignedIn = false;
        document.addEventListener('click', function(event) {
            if (window.__tubePlusIsSignedIn) return;
            const target = event.target && event.target.closest ? event.target.closest('button, a, ytm-button-renderer') : null;
            if (!target) return;
            const label = (target.getAttribute('aria-label') || target.textContent || '').toLowerCase().trim();
            if (label === 'guardar' || label === 'save' || label.includes('guardar en una lista') || label.includes('save to playlist') || label.includes('añadir a lista')) {
                event.preventDefault();
                event.stopImmediatePropagation();
                postMessage('openSaveToPlaylist', {});
            }
        }, true);

        window.addEventListener('popstate', notifyURLChange);
        window.addEventListener('yt-navigate-finish', notifyURLChange);
        window.addEventListener('DOMContentLoaded', notifyURLChange, { once: true });

        window.__tubePlusEnterPiP = function() {
            const video = document.querySelector('video');
            if (!video) return false;
            try {
                if (typeof video.webkitSetPresentationMode === 'function') {
                    const mode = video.webkitPresentationMode === 'picture-in-picture' ? 'inline' : 'picture-in-picture';
                    video.webkitSetPresentationMode(mode);
                    return true;
                }
                if (document.pictureInPictureEnabled && typeof video.requestPictureInPicture === 'function') {
                    if (document.pictureInPictureElement) {
                        document.exitPictureInPicture();
                    } else {
                        video.requestPictureInPicture();
                    }
                    return true;
                }
            } catch (e) {}
            return false;
        };

        window.__tubePlusIsPlaying = function() {
            const video = document.querySelector('video');
            return !!(video && !video.paused && !video.ended && video.readyState > 2);
        };

        window.__tubePlusEnsureBackgroundAudio = function() {
            const video = document.querySelector('video');
            if (!video) return;
            if (video.paused && window.__tubePlusWasPlayingBeforeBg) {
                video.play().catch(function() {});
            }
        };

        window.__tubePlusRebindBackgroundAudio = function() {
            const video = document.querySelector('video');
            if (!video || !window.__tubePlusWasPlayingBeforeBg) return;
            if (!video.__tubePlusMutedAd) {
                if (video.muted) video.muted = false;
                if (video.volume === 0) video.volume = 1;
            }
            if (video.paused) {
                video.play().catch(function() {});
            }
        };

        window.__tubePlusLoop = false;
        window.__tubePlusSpeed = 1.0;

        window.__tubePlusSetLoop = function(enabled) {
            window.__tubePlusLoop = !!enabled;
            const video = document.querySelector('video');
            if (video) video.loop = window.__tubePlusLoop;
        };

        window.__tubePlusSetSpeed = function(rate) {
            window.__tubePlusSpeed = rate;
            const video = document.querySelector('video');
            if (video) video.playbackRate = rate;
        };

        window.__tubePlusSeekBy = function(seconds) {
            const video = document.querySelector('video');
            if (video && isFinite(video.duration)) {
                video.currentTime = Math.max(0, Math.min(video.duration, video.currentTime + seconds));
            }
        };

        window.__tubePlusNextTrack = function() {
            const nextBtn = document.querySelector('.ytp-next-button, [aria-label="Next"], [aria-label="Siguiente"]');
            if (nextBtn) nextBtn.click();
        };

        window.__tubePlusControl = function(action) {
            const video = document.querySelector('video');
            if (!video) return;
            if (action === 'play') video.play().catch(function() {});
            else if (action === 'pause') video.pause();
            else if (action === 'toggle') {
                if (video.paused) video.play().catch(function() {});
                else video.pause();
            }
        };

        document.addEventListener('play', function(e) {
            if (e.target && e.target.tagName === 'VIDEO') {
                e.target.loop = window.__tubePlusLoop;
                if (window.__tubePlusSpeed !== 1.0) {
                    e.target.playbackRate = window.__tubePlusSpeed;
                }
            }
        }, true);

        document.addEventListener('ended', function(e) {
            if (e.target && e.target.tagName === 'VIDEO' && !window.__tubePlusLoop) {
                postMessage('videoEnded', {});
            }
        }, true);
    })();
    """

    private static let backgroundPlaybackScript: String = """
    (function() {
        if (window.__tubePlusBgLoaded) return;
        window.__tubePlusBgLoaded = true;

        try {
            Object.defineProperty(document, 'hidden', { get: () => false, configurable: true });
            Object.defineProperty(document, 'visibilityState', { get: () => 'visible', configurable: true });
            Object.defineProperty(document, 'webkitVisibilityState', { get: () => 'visible', configurable: true });
        } catch (e) {}

        const blockVisibility = function(event) {
            event.stopImmediatePropagation();
        };
        document.addEventListener('visibilitychange', blockVisibility, true);
        document.addEventListener('webkitvisibilitychange', blockVisibility, true);
        window.addEventListener('visibilitychange', blockVisibility, true);
        window.addEventListener('pagehide', blockVisibility, true);
        window.addEventListener('blur', blockVisibility, true);

        // Track whether the video was playing before backgrounding and block WebKit's synthetic pause().
        window.__tubePlusWasPlayingBeforeBg = false;
        const origVideoPause = HTMLMediaElement.prototype.pause;
        HTMLMediaElement.prototype.pause = function() {
            if (document.__tubePlusBgTransition && window.__tubePlusWasPlayingBeforeBg) {
                return;
            }
            return origVideoPause.apply(this, arguments);
        };
        document.addEventListener('play', function(e) {
            if (e.target && e.target.tagName === 'VIDEO') {
                window.__tubePlusWasPlayingBeforeBg = true;
            }
        }, true);
        document.addEventListener('pause', function(e) {
            if (!e.target || e.target.tagName !== 'VIDEO') return;
            if (document.__tubePlusBgTransition && window.__tubePlusWasPlayingBeforeBg) {
                e.target.play().catch(function() {});
            } else {
                window.__tubePlusWasPlayingBeforeBg = false;
            }
        }, true);
    })();
    """

    private static let adBlockPlayerScript: String = """
    (function() {
        if (window.__tubePlusAdBlockLoaded) return;
        window.__tubePlusAdBlockLoaded = true;

        function stripAds(obj) {
            if (!obj || typeof obj !== 'object') return obj;
            const adKeys = ['adPlacements', 'playerAds', 'adSlots', 'adBreakHeartbeatParams'];
            for (const key of adKeys) {
                if (key in obj) {
                    delete obj[key];
                }
            }
            if (obj.playerResponse && typeof obj.playerResponse === 'object') {
                stripAds(obj.playerResponse);
            }
            return obj;
        }

        const origParse = JSON.parse;
        JSON.parse = function(text) {
            if (typeof text !== 'string' ||
                (!text.includes('adPlacements') && !text.includes('playerAds') && !text.includes('adSlots'))) {
                return origParse.apply(this, arguments);
            }
            const result = origParse.apply(this, arguments);
            return stripAds(result);
        };

        const origFetch = window.fetch;
        if (typeof origFetch === 'function') {
            window.fetch = async function(input, init) {
                const url = typeof input === 'string' ? input : (input && input.url) || '';
                const response = await origFetch.apply(this, arguments);
                if (!url.includes('/youtubei/v1/player')) {
                    return response;
                }
                try {
                    const text = await response.clone().text();
                    if (!text.includes('adPlacements') && !text.includes('playerAds') && !text.includes('adSlots')) {
                        return response;
                    }
                    const cleaned = JSON.stringify(stripAds(origParse(text)));
                    return new Response(cleaned, {
                        status: response.status,
                        statusText: response.statusText,
                        headers: response.headers
                    });
                } catch (e) {
                    return response;
                }
            };
        }

        try {
            let initialPlayer = window.ytInitialPlayerResponse;
            Object.defineProperty(window, 'ytInitialPlayerResponse', {
                configurable: true,
                get: () => initialPlayer,
                set: (val) => { initialPlayer = stripAds(val); }
            });
        } catch (e) {}

        function handleResidualAd() {
            const player = document.querySelector('.html5-video-player');
            const video = document.querySelector('video');
            const skipBtn = document.querySelector('.ytp-ad-skip-button, .ytp-skip-ad-button, .ytp-ad-skip-button-modern');
            if (skipBtn) {
                skipBtn.click();
                if (window.webkit?.messageHandlers?.\(bridgeHandlerName)) {
                    window.webkit.messageHandlers.\(bridgeHandlerName).postMessage({ type: 'adBlocked', payload: {} });
                }
            }
            if (player && (player.classList.contains('ad-showing') || player.classList.contains('ad-interrupting'))) {
                if (video) {
                    video.__tubePlusMutedAd = true;
                    video.muted = true;
                    video.playbackRate = 16;
                    if (isFinite(video.duration) && video.duration > 0) {
                        video.currentTime = video.duration;
                    }
                }
            } else if (video && video.__tubePlusMutedAd) {
                video.__tubePlusMutedAd = false;
                video.muted = false;
                video.playbackRate = window.__tubePlusSpeed || 1.0;
            }
        }

        let observer = new MutationObserver(handleResidualAd);
        let observedPlayer = null;
        function attachPlayerObserver() {
            const player = document.querySelector('.html5-video-player');
            if (player && player !== observedPlayer) {
                observer.disconnect();
                observedPlayer = player;
                observer.observe(player, { attributes: true, attributeFilter: ['class'], childList: true });
                handleResidualAd();
            }
        }
        window.addEventListener('yt-navigate-finish', attachPlayerObserver);
        window.addEventListener('DOMContentLoaded', attachPlayerObserver, { once: true });
        attachPlayerObserver();
    })();
    """

    private static let sponsorBlockScript: String = """
    (function() {
        if (window.__tubePlusSponsorBlockLoaded) return;
        window.__tubePlusSponsorBlockLoaded = true;

        window.__tubePlusSegments = Array.isArray(window.__tubePlusPendingSegments)
            ? window.__tubePlusPendingSegments
            : [];
        let lastSkipTimestamp = {};

        window.__tubePlusSetSegments = function(segments) {
            window.__tubePlusSegments = Array.isArray(segments) ? segments : [];
            window.__tubePlusPendingSegments = window.__tubePlusSegments;
            lastSkipTimestamp = {};
            checkSponsorSegments();
        };

        function checkSponsorSegments(targetVideo) {
            const video = targetVideo || document.querySelector('video');
            if (!video || video.readyState < 1) return;

            const segments = window.__tubePlusSegments;
            if (!segments || segments.length === 0) return;

            const t = video.currentTime;
            const now = Date.now();
            for (const seg of segments) {
                if (t >= seg.start && t < seg.end - 0.35) {
                    const lastAt = lastSkipTimestamp[seg.uuid] || 0;
                    if (now - lastAt < 2000) continue;

                    lastSkipTimestamp[seg.uuid] = now;
                    const targetTime = isFinite(video.duration)
                        ? Math.min(seg.end, Math.max(0, video.duration - 0.1))
                        : seg.end;
                    video.currentTime = targetTime;
                    if (window.webkit?.messageHandlers?.\(bridgeHandlerName)) {
                        window.webkit.messageHandlers.\(bridgeHandlerName).postMessage({
                            type: 'sponsorSkipped',
                            payload: { category: seg.category, duration: Math.round(seg.end - seg.start) }
                        });
                    }
                    break;
                }
            }
        }

        document.addEventListener('timeupdate', function(e) {
            if (e.target && e.target.tagName === 'VIDEO') {
                checkSponsorSegments(e.target);
            }
        }, true);

        setInterval(function() {
            const video = document.querySelector('video');
            if (video && !video.paused) {
                checkSponsorSegments(video);
            }
        }, 400);
    })();
    """
}
