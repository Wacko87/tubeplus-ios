import SwiftUI
import WebKit

/// UIViewRepresentable wrapper around WKWebView configured for ad-free YouTube playback, PiP, and background audio.
struct YouTubeWebView: UIViewRepresentable {
    @Bindable var viewModel: PlayerViewModel
    let settings: UserSettings

    func makeCoordinator() -> Coordinator {
        Coordinator(viewModel: viewModel, settings: settings)
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.allowsInlineMediaPlayback = true
        config.allowsPictureInPictureMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []

        let contentController = WKUserContentController()
        contentController.add(context.coordinator, name: ScriptInjector.bridgeHandlerName)
        for script in ScriptInjector.buildUserScripts(settings: settings) {
            contentController.addUserScript(script)
        }
        config.userContentController = contentController

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.customUserAgent = YouTubeURLParser.safariMobileUserAgent
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        webView.scrollView.contentInsetAdjustmentBehavior = .automatic
        webView.isOpaque = false
        webView.backgroundColor = .black
        webView.scrollView.backgroundColor = .black

        let refreshControl = UIRefreshControl()
        refreshControl.tintColor = .white
        refreshControl.addTarget(
            context.coordinator,
            action: #selector(Coordinator.handleRefresh(_:)),
            for: .valueChanged
        )
        webView.scrollView.refreshControl = refreshControl

        context.coordinator.attachObservers(to: webView)
        viewModel.webView = webView

        if settings.adBlockEnabled {
            Task { @MainActor in
                if let ruleList = await AdBlockRules.compileRuleList() {
                    contentController.add(ruleList)
                }
                webView.load(URLRequest(url: YouTubeURLParser.homeURL))
            }
        } else {
            webView.load(URLRequest(url: YouTubeURLParser.homeURL))
        }

        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        context.coordinator.settings = settings
        context.coordinator.syncScriptsIfNeeded(on: webView, settings: settings)
    }

    static func dismantleUIView(_ webView: WKWebView, coordinator: Coordinator) {
        webView.navigationDelegate = nil
        webView.uiDelegate = nil
        webView.configuration.userContentController.removeScriptMessageHandler(
            forName: ScriptInjector.bridgeHandlerName
        )
        coordinator.detachObservers()
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
        private let viewModel: PlayerViewModel
        var settings: UserSettings
        private var observations: [NSKeyValueObservation] = []
        private var hasCheckedInitialAuth = false
        private var wasInAuthFlow = false
        private var lastScriptSignature: String

        init(viewModel: PlayerViewModel, settings: UserSettings) {
            self.viewModel = viewModel
            self.settings = settings
            self.lastScriptSignature = Self.scriptSignature(for: settings)
        }

        private static func scriptSignature(for settings: UserSettings) -> String {
            [
                settings.adBlockEnabled,
                settings.backgroundPlayEnabled,
                settings.sponsorBlockEnabled,
                settings.hideShortsEnabled,
                settings.hideCommentsEnabled,
                settings.hideOpenAppBannerEnabled
            ]
            .map { $0 ? "1" : "0" }
            .joined()
        }

        func syncScriptsIfNeeded(on webView: WKWebView, settings: UserSettings) {
            let signature = Self.scriptSignature(for: settings)
            guard signature != lastScriptSignature else { return }
            lastScriptSignature = signature

            let controller = webView.configuration.userContentController
            controller.removeAllUserScripts()
            for script in ScriptInjector.buildUserScripts(settings: settings) {
                controller.addUserScript(script)
            }
            controller.removeAllContentRuleLists()
            if settings.adBlockEnabled {
                Task { @MainActor in
                    if let ruleList = await AdBlockRules.compileRuleList() {
                        controller.add(ruleList)
                    }
                    webView.reload()
                }
            } else {
                webView.reload()
            }
        }

        func attachObservers(to webView: WKWebView) {
            observations = [
                webView.observe(\.isLoading, options: [.new]) { [weak self] view, _ in
                    Task { @MainActor in
                        guard let self else { return }
                        self.viewModel.isLoading = view.isLoading
                        if !view.isLoading {
                            view.scrollView.refreshControl?.endRefreshing()
                            self.viewModel.reinjectCurrentSegmentsIfNeeded()
                            let isAuth = view.url.map(YouTubeURLParser.isAuthURL) ?? false
                            if isAuth {
                                self.wasInAuthFlow = true
                            } else if !self.hasCheckedInitialAuth || self.wasInAuthFlow {
                                self.hasCheckedInitialAuth = true
                                self.wasInAuthFlow = false
                                await self.viewModel.refreshAuthStatus()
                            }
                        }
                    }
                },
                webView.observe(\.estimatedProgress, options: [.new]) { [weak self] view, _ in
                    Task { @MainActor in
                        self?.viewModel.estimatedProgress = view.estimatedProgress
                    }
                },
                webView.observe(\.canGoBack, options: [.new]) { [weak self] view, _ in
                    Task { @MainActor in
                        self?.viewModel.canGoBack = view.canGoBack
                    }
                },
                webView.observe(\.canGoForward, options: [.new]) { [weak self] view, _ in
                    Task { @MainActor in
                        self?.viewModel.canGoForward = view.canGoForward
                    }
                },
                webView.observe(\.title, options: [.new]) { [weak self] view, _ in
                    Task { @MainActor in
                        if let title = view.title, !title.isEmpty {
                            self?.viewModel.handleTitleChange(title)
                        }
                    }
                },
                webView.observe(\.url, options: [.new]) { [weak self] view, _ in
                    Task { @MainActor in
                        guard let self, let url = view.url else { return }
                        self.viewModel.handleURLChange(url, settings: self.settings)
                    }
                }
            ]
        }

        func detachObservers() {
            observations.removeAll()
        }

        @objc func handleRefresh(_ sender: UIRefreshControl) {
            viewModel.reload()
        }

        nonisolated func userContentController(
            _ userContentController: WKUserContentController,
            didReceive message: WKScriptMessage
        ) {
            MainActor.assumeIsolated {
                guard message.name == ScriptInjector.bridgeHandlerName,
                      message.frameInfo.isMainFrame,
                      YouTubeURLParser.isYouTubeHost(message.frameInfo.securityOrigin.host),
                      let parsed = BridgeMessage(rawBody: message.body) else {
                    return
                }
                viewModel.handleBridgeMessage(parsed, settings: settings)
            }
        }

        nonisolated func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void
        ) {
            MainActor.assumeIsolated {
                guard let url = navigationAction.request.url else {
                    decisionHandler(.cancel)
                    return
                }
                let isMainFrame = navigationAction.targetFrame?.isMainFrame ?? true
                if !isMainFrame {
                    decisionHandler(YouTubeURLParser.isAllowedWebViewNavigation(url) ? .allow : .cancel)
                    return
                }
                if !YouTubeURLParser.isAllowedWebViewNavigation(url) {
                    if navigationAction.navigationType == .linkActivated, url.scheme?.lowercased() == "https" {
                        UIApplication.shared.open(url)
                    }
                    decisionHandler(.cancel)
                    return
                }
                if settings.hideShortsEnabled,
                   let watchURL = YouTubeURLParser.convertShortsToWatchURL(url) {
                    decisionHandler(.cancel)
                    webView.load(URLRequest(url: watchURL))
                    return
                }
                decisionHandler(.allow)
            }
        }

        nonisolated func webView(
            _ webView: WKWebView,
            createWebViewWith configuration: WKWebViewConfiguration,
            for navigationAction: WKNavigationAction,
            windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            MainActor.assumeIsolated {
                if navigationAction.targetFrame == nil,
                   let url = navigationAction.request.url,
                   YouTubeURLParser.isAllowedWebViewNavigation(url) {
                    webView.load(URLRequest(url: url))
                }
            }
            return nil
        }
    }
}
