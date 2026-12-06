import SwiftUI

/// Primary player container styled in Minimalist Swiss Light (warm off-white #F8F8F6, 1px hairlines, #E11D48 scarlet accent).
struct MainPlayerView: View {
    @Bindable var viewModel: PlayerViewModel
    @Bindable var settings: UserSettings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showingSettings = false
    @State private var showingPlaylists = false
    @State private var isToolbarCollapsed = false

    var body: some View {
        ZStack(alignment: .top) {
            TubeTheme.swissCanvas.ignoresSafeArea()

            VStack(spacing: 0) {
                if !isToolbarCollapsed {
                    topControlBar
                        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                }

                if viewModel.isLoading {
                    loadingBar
                } else if !isToolbarCollapsed {
                    Rectangle()
                        .fill(TubeTheme.swissHairline)
                        .frame(height: 1)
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
                .fill(TubeTheme.playCrimson)
                .frame(width: max(0, proxy.size.width * viewModel.estimatedProgress), height: 2)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: viewModel.estimatedProgress)
        }
        .frame(height: 2)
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
        .background(TubeTheme.swissCanvas)
    }

    private var navigationCluster: some View {
        HStack(spacing: 8) {
            Button("Back", systemImage: "chevron.left", action: viewModel.goBack)
                .labelStyle(.iconOnly)
                .frame(minWidth: 34, minHeight: 34)
                .contentShape(Rectangle())
                .disabled(!viewModel.canGoBack)
                .opacity(viewModel.canGoBack ? 1 : 0.28)

            Button("Forward", systemImage: "chevron.right", action: viewModel.goForward)
                .labelStyle(.iconOnly)
                .frame(minWidth: 34, minHeight: 34)
                .contentShape(Rectangle())
                .disabled(!viewModel.canGoForward)
                .opacity(viewModel.canGoForward ? 1 : 0.28)

            Button("Home", systemImage: "house.fill", action: viewModel.goHome)
                .labelStyle(.iconOnly)
                .frame(minWidth: 34, minHeight: 34)
                .contentShape(Rectangle())
        }
        .font(.system(size: 17, weight: .semibold))
        .foregroundStyle(TubeTheme.swissInk)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .modifier(SwissPillModifier())
    }

    private var brandStatusPill: some View {
        Group {
            if let remaining = viewModel.sleepTimerRemainingSeconds {
                Label(formatTimer(remaining), systemImage: "moon.fill")
                    .font(.caption.weight(.bold))
                    .lineLimit(1)
                    .fixedSize()
                    .foregroundStyle(TubeTheme.swissInk)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .modifier(SwissPillModifier())
            } else if viewModel.activeSegmentsCount > 0 && settings.sponsorBlockEnabled {
                Label("\(viewModel.activeSegmentsCount)", systemImage: "shield.checkered")
                    .font(.caption.weight(.bold))
                    .lineLimit(1)
                    .fixedSize()
                    .foregroundStyle(TubeTheme.playCrimson)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .modifier(SwissPillModifier())
                    .accessibilityLabel("\(viewModel.activeSegmentsCount) SponsorBlock segments")
            } else {
                Image(systemName: "play.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 30, height: 30)
                    .background(TubeTheme.playCrimson, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .accessibilityHidden(true)
            }
        }
    }

    private var actionCluster: some View {
        HStack(spacing: 6) {
            Button("Local Playlists", systemImage: "music.note.list") {
                showingPlaylists = true
            }
            .labelStyle(.iconOnly)
            .frame(minWidth: 34, minHeight: 34)
            .contentShape(Rectangle())

            Button("Picture in Picture", systemImage: "pip.enter", action: viewModel.togglePiP)
                .labelStyle(.iconOnly)
                .frame(minWidth: 34, minHeight: 34)
                .contentShape(Rectangle())

            quickActionsMenu
                .frame(minWidth: 34, minHeight: 34)
                .contentShape(Rectangle())

            Button("Settings", systemImage: "gearshape.fill") {
                showingSettings = true
            }
            .labelStyle(.iconOnly)
            .frame(minWidth: 34, minHeight: 34)
            .contentShape(Rectangle())
        }
        .font(.system(size: 17, weight: .semibold))
        .foregroundStyle(TubeTheme.swissInk)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .modifier(SwissPillModifier())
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
                .foregroundStyle(TubeTheme.swissInk)
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                .modifier(SwissPillModifier())
        }
    }

    private func statusPill(text: String) -> some View {
        Label {
            Text(text)
                .foregroundStyle(TubeTheme.swissInk)
        } icon: {
            Image(systemName: "forward.fill")
                .foregroundStyle(TubeTheme.playCrimson)
        }
        .font(.caption.weight(.semibold))
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .modifier(SwissPillModifier())
    }

    private func formatTimer(_ seconds: Int) -> String {
        let m = seconds / 60
        let s = seconds % 60
        return String(format: "%d:%02d", m, s)
    }
}

private struct SwissPillModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(TubeTheme.swissCard, in: Capsule())
            .overlay(Capsule().stroke(TubeTheme.swissHairline, lineWidth: 1))
            .shadow(color: TubeTheme.swissInk.opacity(0.06), radius: 6, y: 2)
    }
}
