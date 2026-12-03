import SwiftUI

/// Modern Pro settings sheet with hero protection card, color-coded toggles, and session telemetry.
struct SettingsView: View {
    @Bindable var settings: UserSettings
    @Bindable var viewModel: PlayerViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var isClearingCache = false

    private let crimson = TubeTheme.playCrimson

    var body: some View {
        NavigationStack {
            List {
                heroHeaderSection
                accountSection
                playbackSection
                cleanupSection
                sponsorBlockSection
                statsSection
                actionsSection
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(TubeTheme.oledBlack.ignoresSafeArea())
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var heroHeaderSection: some View {
        Section {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [crimson, Color(red: 0.65, green: 0.05, blue: 0.12)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 56, height: 56)
                        .shadow(color: crimson.opacity(0.35), radius: 10, y: 4)

                    Image(systemName: "play.fill")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(.white)
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text("TubePlus")
                            .font(.title3.weight(.bold))
                        Text("PRO")
                            .font(.caption2.weight(.heavy))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(crimson, in: Capsule())
                    }

                    Text(
                        settings.adBlockEnabled
                            ? "Ad-Blocking & Protection Active"
                            : "Standard Mode"
                    )
                    .font(.caption)
                    .foregroundStyle(settings.adBlockEnabled ? .green : .secondary)
                }

                Spacer()
            }
            .padding(.vertical, 6)
        }
        .listRowBackground(
            LinearGradient(
                colors: [TubeTheme.midnightAccent, TubeTheme.cinemaSurface],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
    }

    private var accountSection: some View {
        Section {
            HStack(spacing: 12) {
                SettingIconBadge(
                    systemName: viewModel.isSignedIn ? "person.crop.circle.badge.checkmark" : "person.crop.circle",
                    color: viewModel.isSignedIn ? .green : .gray
                )

                VStack(alignment: .leading, spacing: 2) {
                    Text(viewModel.isSignedIn ? "Google Account Connected" : "Guest Session")
                        .font(.subheadline.weight(.semibold))
                    Text(viewModel.isSignedIn ? "Subscriptions & history synced" : "Sign in to sync subscriptions")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                if viewModel.isSignedIn {
                    Button("Sign Out", role: .destructive) {
                        Task {
                            await viewModel.signOutGoogle()
                            dismiss()
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                } else {
                    Button("Sign In") {
                        viewModel.openGoogleSignIn()
                        dismiss()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(crimson)
                    .controlSize(.small)
                }
            }
            .padding(.vertical, 2)
        } header: {
            Text("Account & Sync")
        }

    }

    private var playbackSection: some View {
        Section {
            Toggle(isOn: $settings.adBlockEnabled) {
                Label {
                    Text("Block Video & Banner Ads")
                } icon: {
                    SettingIconBadge(systemName: "shield.lefthalf.filled", color: crimson)
                }
            }

            Toggle(isOn: $settings.backgroundPlayEnabled) {
                Label {
                    Text("Background Audio Playback")
                } icon: {
                    SettingIconBadge(systemName: "waveform", color: .indigo)
                }
            }

            Toggle(isOn: $settings.autoPiPEnabled) {
                Label {
                    Text("Auto Picture-in-Picture")
                } icon: {
                    SettingIconBadge(systemName: "pip.enter", color: .blue)
                }
            }
        } header: {
            Text("Playback & Ad Blocking")
        } footer: {
            Text("Keep Auto Picture-in-Picture off for audio-only playback while using other apps.")
        }
        .listRowBackground(TubeTheme.cinemaSurface)
    }

    private var cleanupSection: some View {
        Section {
            Toggle(isOn: $settings.hideShortsEnabled) {
                Label {
                    Text("Hide Shorts")
                } icon: {
                    SettingIconBadge(systemName: "eye.slash.fill", color: .purple)
                }
            }

            Toggle(isOn: $settings.hideOpenAppBannerEnabled) {
                Label {
                    Text("Hide Open-in-App & Upsells")
                } icon: {
                    SettingIconBadge(systemName: "sparkles", color: .orange)
                }
            }

            Toggle(isOn: $settings.hideCommentsEnabled) {
                Label {
                    Text("Hide Comments")
                } icon: {
                    SettingIconBadge(systemName: "text.bubble.fill", color: .teal)
                }
            }
        } header: {
            Text("Interface Cleanup")
        }
        .onChange(of: [
            settings.hideShortsEnabled,
            settings.hideOpenAppBannerEnabled,
            settings.hideCommentsEnabled
        ]) { _, _ in
            viewModel.applyLiveCSS(settings: settings)
        }
        .listRowBackground(TubeTheme.cinemaSurface)
    }

    private var sponsorBlockSection: some View {
        Section {
            Toggle(isOn: $settings.sponsorBlockEnabled) {
                Label {
                    Text("Enable SponsorBlock")
                } icon: {
                    SettingIconBadge(systemName: "forward.end.fill", color: .green)
                }
            }

            if settings.sponsorBlockEnabled {
                ForEach(SponsorCategory.allCases) { category in
                    Toggle(
                        category.displayName,
                        isOn: Binding(
                            get: { settings.enabledSponsorCategories.contains(category) },
                            set: { _ in settings.toggleCategory(category) }
                        )
                    )
                    .font(.subheadline)
                }
            }
        } header: {
            Text("SponsorBlock")
        } footer: {
            Text("Automatically skips sponsored segments using community timestamps.")
        }
        .listRowBackground(TubeTheme.cinemaSurface)
    }

    private var statsSection: some View {
        Section("Session Telemetry") {
            HStack(spacing: 12) {
                StatTile(
                    title: "Ads Blocked",
                    value: viewModel.blockedAdsCount,
                    systemImage: "shield.fill",
                    accent: crimson
                )
                StatTile(
                    title: "Sponsors Skipped",
                    value: viewModel.skippedSegmentsCount,
                    systemImage: "forward.fill",
                    accent: .green
                )
            }
            .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
            .listRowBackground(Color.clear)
        }
    }

    private var actionsSection: some View {
        Section {
            Button {
                viewModel.rebuildScriptsAndReload(settings: settings)
                dismiss()
            } label: {
                HStack {
                    Spacer()
                    Label("Apply & Reload Player", systemImage: "arrow.clockwise")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                }
            }
            .foregroundStyle(.white)
            .listRowBackground(crimson)

            Button(role: .destructive) {
                isClearingCache = true
                Task {
                    await viewModel.clearWebCache()
                    isClearingCache = false
                }
            } label: {
                HStack {
                    Spacer()
                    Label(
                        isClearingCache ? "Clearing Cache..." : "Clear WebKit Cache & Cookies",
                        systemImage: "trash"
                    )
                    .font(.subheadline.weight(.medium))
                    Spacer()
                }
            }
            .disabled(isClearingCache)
            .listRowBackground(TubeTheme.cinemaSurface)
        }
    }
}

private struct SettingIconBadge: View {
    let systemName: String
    let color: Color

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 28, height: 28)
            .background(color.gradient, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
    }
}

private struct StatTile: View {
    let title: String
    let value: Int
    let systemImage: String
    let accent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: systemImage)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(accent)
                Text(title)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
            }
            Text("\(value)")
                .font(.system(.title2, design: .rounded, weight: .bold))
                .foregroundStyle(.white)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(TubeTheme.cinemaSurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(TubeTheme.iceText.opacity(0.08), lineWidth: 0.75)
        )
    }
}
