import SwiftUI

/// Primary player container with spacious Liquid Glass controls, SponsorBlock toast, and Zen mode.
struct MainPlayerView: View {
    @Bindable var viewModel: PlayerViewModel
    @Bindable var settings: UserSettings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showingSettings = false
    @State private var showingPlaylists = false
    @State private var isToolbarCollapsed = false

    private let crimson = TubeTheme.playCrimson

    var body: some View {
        ZStack(alignment: .top) {
            TubeTheme.oledBlack.ignoresSafeArea()

            VStack(spacing: 0) {
                if !isToolbarCollapsed {
                    topControlBar
                        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                }

                if viewModel.isLoading {
                    loadingBar
                }

                ZStack(alignment: .bottom) {
                    YouTubeWebView(viewModel: viewModel, settings: settings)
                        .ignoresSafeArea(edges: .bottom)

                    if let banner = viewModel.statusBannerText {
                        statusPill(text: banner)
                            .padding(.bottom, 28)
                            .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                    }
                }
            }

            if isToolbarCollapsed {
                collapsedRestoreButton
                    .padding(.top, 6)
                    .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.86), value: isToolbarCollapsed)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: viewModel.statusBannerText)
        .sheet(isPresented: $showingSettings) {
            SettingsView(settings: settings, viewModel: viewModel)
        }
        .sheet(isPresented: $showingPlaylists) {
            PlaylistsView(viewModel: viewModel)
        }
        .sheet(isPresented: $viewModel.showingSaveToPlaylist) {
            SaveToPlaylistSheet(viewModel: viewModel)
        }
    }

    private var loadingBar: some View {
        GeometryReader { proxy in
            Rectangle()
                .fill(
                    LinearGradient(
                        colors: [crimson, Color(red: 1.0, green: 0.36, blue: 0.25)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(width: max(0, proxy.size.width * viewModel.estimatedProgress), height: 2.5)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: viewModel.estimatedProgress)
        }
        .frame(height: 2.5)
    }

    private var topControlBar: some View {
        HStack(spacing: 10) {
            navigationCluster

            Spacer(minLength: 4)

            brandStatusPill

            Spacer(minLength: 4)

            actionCluster
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            LinearGradient(
                colors: [TubeTheme.cinemaSurface.opacity(0.9), TubeTheme.oledBlack],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }

    private var navigationCluster: some View {
        HStack(spacing: 18) {
            Button("Back", systemImage: "chevron.left", action: viewModel.goBack)
                .labelStyle(.iconOnly)
                .disabled(!viewModel.canGoBack)
                .opacity(viewModel.canGoBack ? 1 : 0.32)

            Button("Forward", systemImage: "chevron.right", action: viewModel.goForward)
                .labelStyle(.iconOnly)
                .disabled(!viewModel.canGoForward)
                .opacity(viewModel.canGoForward ? 1 : 0.32)

            Button("Home", systemImage: "house.fill", action: viewModel.goHome)
                .labelStyle(.iconOnly)
        }
        .font(.system(size: 17, weight: .semibold))
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .modifier(TubeGlassCapsule(interactive: true))
    }

    private var brandStatusPill: some View {
        Group {
            if let remaining = viewModel.sleepTimerRemainingSeconds {
                Label(formatTimer(remaining), systemImage: "moon.fill")
                    .font(.caption.weight(.bold))
                    .lineLimit(1)
                    .fixedSize()
                    .foregroundStyle(.indigo)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(.indigo.opacity(0.18), in: Capsule())
                    .overlay(Capsule().stroke(.indigo.opacity(0.4), lineWidth: 0.75))
            } else if viewModel.activeSegmentsCount > 0 && settings.sponsorBlockEnabled {
                Label("\(viewModel.activeSegmentsCount)", systemImage: "shield.checkered")
                    .font(.caption.weight(.bold))
                    .lineLimit(1)
                    .fixedSize()
                    .foregroundStyle(.green)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(.green.opacity(0.16), in: Capsule())
                    .overlay(Capsule().stroke(.green.opacity(0.35), lineWidth: 0.75))
                    .accessibilityLabel("\(viewModel.activeSegmentsCount) SponsorBlock segments")
            } else {
                Image(systemName: "play.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 28, height: 28)
                    .background(
                        LinearGradient(
                            colors: [crimson, Color(red: 0.68, green: 0.05, blue: 0.12)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                    )
                    .shadow(color: crimson.opacity(0.35), radius: 6, y: 2)
                    .accessibilityHidden(true)
            }
        }
    }

    private var actionCluster: some View {
        HStack(spacing: 18) {
            Button("Local Playlists", systemImage: "music.note.list") {
                showingPlaylists = true
            }
            .labelStyle(.iconOnly)

            Button("Picture in Picture", systemImage: "pip.enter", action: viewModel.togglePiP)
                .labelStyle(.iconOnly)

            quickActionsMenu

            Button("Settings", systemImage: "gearshape.fill") {
                showingSettings = true
            }
            .labelStyle(.iconOnly)
        }
        .font(.system(size: 17, weight: .semibold))
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .modifier(TubeGlassCapsule(interactive: true))
    }

    private var quickActionsMenu: some View {
        Menu {
            if viewModel.currentVideoID != nil {
                Button {
                    viewModel.showingSaveToPlaylist = true
                } label: {
                    Label("Save Video to Playlist", systemImage: "plus.circle")
                }
            }

            Button {
                viewModel.openClipboardLink()
            } label: {
                Label("Open Copied Link", systemImage: "link.badge.plus")
            }

            Button {
                viewModel.reload()
            } label: {
                Label("Reload Page", systemImage: "arrow.clockwise")
            }

            Divider()

            Button {
                viewModel.toggleLoop()
            } label: {
                Label(
                    viewModel.isLoopEnabled ? "Disable Loop" : "Loop Video",
                    systemImage: viewModel.isLoopEnabled ? "repeat.1" : "repeat"
                )
            }

            Menu {
                ForEach([1.0, 1.25, 1.5, 2.0], id: \.self) { rate in
                    Button {
                        viewModel.setPlaybackSpeed(rate)
                    } label: {
                        HStack {
                            Text("\(String(format: "%.2g", rate))x")
                            if viewModel.playbackSpeed == rate {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                Label(
                    "Speed (\(String(format: "%.2g", viewModel.playbackSpeed))x)",
                    systemImage: "gauge.with.dots.needle.67percent"
                )
            }

            Menu {
                ForEach([15, 30, 45, 60], id: \.self) { mins in
                    Button("\(mins) minutes") {
                        viewModel.startSleepTimer(minutes: mins)
                    }
                }
                if viewModel.sleepTimerRemainingSeconds != nil {
                    Divider()
                    Button("Cancel Sleep Timer", role: .destructive) {
                        viewModel.cancelSleepTimer()
                    }
                }
            } label: {
                Label("Sleep Timer", systemImage: "moon.zzz.fill")
            }

            Divider()

            Button {
                if viewModel.isSignedIn {
                    showingSettings = true
                } else {
                    viewModel.openGoogleSignIn()
                }
            } label: {
                Label(
                    viewModel.isSignedIn ? "Google Account Connected" : "Sign In with Google",
                    systemImage: viewModel.isSignedIn ? "person.crop.circle.badge.checkmark" : "person.crop.circle"
                )
            }

            Button {
                isToolbarCollapsed = true
            } label: {
                Label("Hide Top Bar (Zen Mode)", systemImage: "chevron.up")
            }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .accessibilityLabel("Quick Actions")
    }

    private var collapsedRestoreButton: some View {
        Button {
            isToolbarCollapsed = false
        } label: {
            Label("Show Controls", systemImage: "chevron.down")
                .labelStyle(.iconOnly)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(.white.opacity(0.9))
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                .modifier(TubeGlassCapsule(interactive: true))
        }
    }

    private func statusPill(text: String) -> some View {
        Label(text, systemImage: "forward.fill")
            .font(.caption.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .modifier(TubeGlassCapsule(interactive: false))
    }

    private func formatTimer(_ seconds: Int) -> String {
        let m = seconds / 60
        let s = seconds % 60
        return String(format: "%d:%02d", m, s)
    }
}

/// Applies iOS 26+ Liquid Glass on supported systems with a crisp frosted dark fallback on iOS 17–25.
private struct TubeGlassCapsule: ViewModifier {
    let interactive: Bool

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content
                .glassEffect(
                    interactive ? .regular.interactive() : .regular,
                    in: .capsule
                )
        } else {
            content
                .background(TubeTheme.cinemaSurface.opacity(0.86), in: Capsule())
                .overlay(
                    Capsule()
                        .stroke(TubeTheme.iceText.opacity(0.14), lineWidth: 0.75)
                )
                .shadow(color: TubeTheme.oledBlack.opacity(0.5), radius: 10, y: 4)
        }
    }
}
