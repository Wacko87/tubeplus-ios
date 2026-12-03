import SwiftUI

/// Primary player container with modern floating glass controls, SponsorBlock toast, and Zen mode.
struct MainPlayerView: View {
    @Bindable var viewModel: PlayerViewModel
    @Bindable var settings: UserSettings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showingSettings = false
    @State private var showingPlaylists = false
    @State private var showingSaveToPlaylist = false
    @State private var isToolbarCollapsed = false

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.ignoresSafeArea()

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
        .sheet(isPresented: $showingSaveToPlaylist) {
            SaveToPlaylistSheet(viewModel: viewModel)
        }
    }

    private var loadingBar: some View {
        GeometryReader { proxy in
            Rectangle()
                .fill(
                    LinearGradient(
                        colors: [Color(red: 0.95, green: 0.14, blue: 0.18), Color(red: 1.0, green: 0.36, blue: 0.25)],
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
        HStack(spacing: 6) {
            navigationCluster

            Spacer(minLength: 2)

            brandStatusPill

            Spacer(minLength: 2)

            actionCluster
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            LinearGradient(
                colors: [Color(white: 0.06), Color.black.opacity(0.92)],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }

    private var navigationCluster: some View {
        HStack(spacing: 12) {
            Button("Back", systemImage: "chevron.left", action: viewModel.goBack)
                .labelStyle(.iconOnly)
                .disabled(!viewModel.canGoBack)
                .opacity(viewModel.canGoBack ? 1 : 0.35)

            Button("Forward", systemImage: "chevron.right", action: viewModel.goForward)
                .labelStyle(.iconOnly)
                .disabled(!viewModel.canGoForward)
                .opacity(viewModel.canGoForward ? 1 : 0.35)

            Button("Home", systemImage: "house.fill", action: viewModel.goHome)
                .labelStyle(.iconOnly)
        }
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(.white)
        .padding(.horizontal, 11)
        .padding(.vertical, 7)
        .modifier(TubeGlassCapsule(interactive: true))
    }

    private var brandStatusPill: some View {
        Group {
            if let remaining = viewModel.sleepTimerRemainingSeconds {
                Label(formatTimer(remaining), systemImage: "moon.fill")
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                    .fixedSize()
                    .foregroundStyle(.indigo)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(.indigo.opacity(0.16), in: Capsule())
                    .overlay(Capsule().stroke(.indigo.opacity(0.35), lineWidth: 0.5))
            } else if viewModel.activeSegmentsCount > 0 && settings.sponsorBlockEnabled {
                Label("\(viewModel.activeSegmentsCount) SB", systemImage: "shield.checkered")
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                    .fixedSize()
                    .foregroundStyle(.green)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(.green.opacity(0.14), in: Capsule())
                    .overlay(Capsule().stroke(.green.opacity(0.3), lineWidth: 0.5))
                    .accessibilityLabel("\(viewModel.activeSegmentsCount) SponsorBlock segments")
            } else {
                HStack(spacing: 5) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 18, height: 18)
                        .background(
                            LinearGradient(
                                colors: [Color(red: 0.95, green: 0.14, blue: 0.18), Color(red: 0.72, green: 0.06, blue: 0.14)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            in: RoundedRectangle(cornerRadius: 5, style: .continuous)
                        )
                    Text("TubePlus")
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                        .fixedSize()
                        .foregroundStyle(.white.opacity(0.9))
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 5)
            }
        }
    }

    private var actionCluster: some View {
        HStack(spacing: 12) {
            Button("Picture in Picture", systemImage: "pip.enter", action: viewModel.togglePiP)
                .labelStyle(.iconOnly)

            Button("Reload", systemImage: "arrow.clockwise", action: viewModel.reload)
                .labelStyle(.iconOnly)

            Button {
                if viewModel.isSignedIn {
                    showingSettings = true
                } else {
                    viewModel.openGoogleSignIn()
                }
            } label: {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: viewModel.isSignedIn ? "person.crop.circle.fill" : "person.crop.circle")
                    if viewModel.isSignedIn {
                        Circle()
                            .fill(.green)
                            .frame(width: 7, height: 7)
                            .offset(x: 2, y: -1)
                    }
                }
            }
            .accessibilityLabel(viewModel.isSignedIn ? "Google Account Connected" : "Sign In with Google")

            Button("Settings", systemImage: "slider.horizontal.3") {
                showingSettings = true
            }
            .labelStyle(.iconOnly)

            quickActionsMenu

            Button("Hide Toolbar", systemImage: "chevron.up") {
                isToolbarCollapsed = true
            }
            .labelStyle(.iconOnly)
            .foregroundStyle(.white.opacity(0.7))
        }
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(.white)
        .padding(.horizontal, 11)
        .padding(.vertical, 7)
        .modifier(TubeGlassCapsule(interactive: true))
    }

    private var quickActionsMenu: some View {
        Menu {
            Button {
                showingPlaylists = true
            } label: {
                Label("Local Playlists", systemImage: "music.note.list")
            }

            if viewModel.currentVideoID != nil {
                Button {
                    showingSaveToPlaylist = true
                } label: {
                    Label("Save Video to Playlist", systemImage: "plus.circle")
                }
            }

            Divider()

            Button {
                viewModel.openClipboardLink()
            } label: {
                Label("Open Copied Link", systemImage: "link.badge.plus")
            }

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
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .accessibilityLabel("Quick Actions")
    }

    private func formatTimer(_ seconds: Int) -> String {
        let m = seconds / 60
        let s = seconds % 60
        return String(format: "%d:%02d", m, s)
    }

    private var collapsedRestoreButton: some View {
        Button {
            isToolbarCollapsed = false
        } label: {
            Label("Show Controls", systemImage: "chevron.down")
                .labelStyle(.iconOnly)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.white.opacity(0.85))
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
                .modifier(TubeGlassCapsule(interactive: true))
        }
    }

    private func statusPill(text: String) -> some View {
        Label(text, systemImage: "forward.fill")
            .font(.caption.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .modifier(TubeGlassCapsule(interactive: false))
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
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(
                    Capsule()
                        .stroke(.white.opacity(0.14), lineWidth: 0.75)
                )
                .shadow(color: .black.opacity(0.35), radius: 8, y: 3)
        }
    }
}
