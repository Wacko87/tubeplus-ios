import SwiftUI

/// Primary player container with compact navigation bar, SponsorBlock toast, and settings sheet.
struct MainPlayerView: View {
    @Bindable var viewModel: PlayerViewModel
    @Bindable var settings: UserSettings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showingSettings = false

    var body: some View {
        VStack(spacing: 0) {
            topToolbar

            if viewModel.isLoading {
                ProgressView(value: viewModel.estimatedProgress)
                    .progressViewStyle(.linear)
                    .tint(.red)
                    .frame(height: 2)
            }

            ZStack(alignment: .bottom) {
                YouTubeWebView(viewModel: viewModel, settings: settings)
                    .ignoresSafeArea(edges: .bottom)

                if let banner = viewModel.statusBannerText {
                    statusPill(text: banner)
                        .padding(.bottom, 24)
                        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
        .background(Color.black.ignoresSafeArea())
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: viewModel.statusBannerText)
        .sheet(isPresented: $showingSettings) {
            SettingsView(settings: settings, viewModel: viewModel)
        }
    }

    private var topToolbar: some View {
        HStack(spacing: 14) {
            Button("Back", systemImage: "chevron.left", action: viewModel.goBack)
                .labelStyle(.iconOnly)
                .font(.system(size: 16, weight: .semibold))
                .disabled(!viewModel.canGoBack)

            Button("Forward", systemImage: "chevron.right", action: viewModel.goForward)
                .labelStyle(.iconOnly)
                .font(.system(size: 16, weight: .semibold))
                .disabled(!viewModel.canGoForward)

            Button("Home", systemImage: "house", action: viewModel.goHome)
                .labelStyle(.iconOnly)
                .font(.system(size: 15, weight: .medium))

            Spacer()

            if viewModel.activeSegmentsCount > 0 && settings.sponsorBlockEnabled {
                Label("\(viewModel.activeSegmentsCount)", systemImage: "shield.checkered")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.green)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(.green.opacity(0.15), in: Capsule())
                    .accessibilityLabel("\(viewModel.activeSegmentsCount) SponsorBlock segments")
            }

            Button("Picture in Picture", systemImage: "pip.enter", action: viewModel.togglePiP)
                .labelStyle(.iconOnly)
                .font(.system(size: 16, weight: .medium))

            Button("Reload", systemImage: "arrow.clockwise", action: viewModel.reload)
                .labelStyle(.iconOnly)
                .font(.system(size: 15, weight: .medium))

            Button {
                if viewModel.isSignedIn {
                    showingSettings = true
                } else {
                    viewModel.openGoogleSignIn()
                }
            } label: {
                Image(systemName: viewModel.isSignedIn ? "person.crop.circle.fill" : "person.crop.circle")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(viewModel.isSignedIn ? .green : .white)
            }
            .accessibilityLabel(viewModel.isSignedIn ? "Google Account Connected" : "Sign In with Google")

            Button {
                showingSettings = true
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 16, weight: .medium))
            }
            .accessibilityLabel("Settings")
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color(white: 0.08))
    }

    private func statusPill(text: String) -> some View {
        Label(text, systemImage: "forward.fill")
            .font(.caption.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().stroke(.white.opacity(0.15), lineWidth: 0.5))
    }
}
