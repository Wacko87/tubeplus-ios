import SwiftUI

@main
struct TubePlusApp: App {
    @State private var settings = UserSettings()
    @State private var viewModel = PlayerViewModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            MainPlayerView(viewModel: viewModel, settings: settings)
                .preferredColorScheme(.dark)
                .onAppear {
                    AudioSessionManager.configure(backgroundEnabled: settings.backgroundPlayEnabled)
                }
                .onChange(of: settings.backgroundPlayEnabled) { _, newValue in
                    AudioSessionManager.configure(backgroundEnabled: newValue)
                }
                .onChange(of: scenePhase) { _, newPhase in
                    if newPhase == .background || newPhase == .inactive {
                        viewModel.handleBackgroundTransition(settings: settings)
                    }
                }
                .onOpenURL { url in
                    viewModel.openExternalURL(url)
                }
        }
    }
}
