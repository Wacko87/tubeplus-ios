import SwiftUI

@main
struct TubePlusApp: App {
    @State private var settings = UserSettings()
    @State private var viewModel = PlayerViewModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            MainPlayerView(viewModel: viewModel, settings: settings)
                .preferredColorScheme(.light)
                .onAppear {
                    AudioSessionManager.configure(backgroundEnabled: settings.backgroundPlayEnabled)
                }
                .onChange(of: settings.backgroundPlayEnabled) { _, newValue in
                    AudioSessionManager.configure(backgroundEnabled: newValue)
                }
                .onChange(of: scenePhase) { oldPhase, newPhase in
                    if newPhase == .background && oldPhase != .background {
                        viewModel.handleBackgroundTransition(settings: settings)
                    }
                }
                .onOpenURL { url in
                    viewModel.openExternalURL(url)
                }
        }
    }
}
