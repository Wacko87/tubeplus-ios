import SwiftUI

/// Minimalist Swiss Light settings view with crisp white cards, 1px hairline dividers, and scarlet accents.
struct SettingsView: View {
    @Bindable var settings: UserSettings
    @Bindable var viewModel: PlayerViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var isClearingCache = false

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
            .background(TubeTheme.swissCanvas.ignoresSafeArea())
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .foregroundStyle(TubeTheme.playCrimson)
                }
            }
        }
        .preferredColorScheme(.light)
    }

    private var heroHeaderSection: some View {
        Section {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(TubeTheme.playCrimson)
                        .frame(width: 52, height: 52)

                    Image(systemName: "play.fill")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(.white)
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text("TubePlus")
                            .font(.title3.weight(.bold))
                            .foregroundStyle(TubeTheme.swissInk)
                        Text("SWISS")
                            .font(.caption2.weight(.heavy))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(TubeTheme.swissInk, in: Capsule())
                    }

                    Text(
                        settings.adBlockEnabled
                            ? "Ad-Blocking & Protection Active"
                            : "Standard Mode"
                    )
                    .font(.caption.weight(.medium))
                    .foregroundStyle(settings.adBlockEnabled ? TubeTheme.playCrimson : TubeTheme.swissMuted)
                }

                Spacer()
            }
            .padding(.vertical, 6)
        }
        .listRowBackground(TubeTheme.swissCard)
    }

    private var accountSection: some View {
        Section {
            HStack(spacing: 12) {
                SettingIconBadge(
                    systemName: viewModel.isSignedIn ? "person.crop.circle.badge.checkmark" : "person.crop.circle",
                    color: viewModel.isSignedIn ? .green : TubeTheme.swissMuted
                )

                VStack(alignment: .leading, spacing: 2) {
                    Text(viewModel.isSignedIn ? "Google Account Connected" : "Guest Session")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(TubeTheme.swissInk)
                    Text(viewModel.isSignedIn ? "Subscriptions & history synced" : "Sign in to sync subscriptions")
                        .font(.caption)
                        .foregroundStyle(TubeTheme.swissMuted)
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
                    .tint(TubeTheme.playCrimson)
                    .controlSize(.small)
                }
            }
            .padding(.vertical, 2)
        } header: {
            Text("Account & Sync")
        }
        .listRowBackground(TubeTheme.swissCard)
    }

    private var playbackSection: some View {
        Section {
            Toggle(isOn: $settings.adBlockEnabled) {
                Label {
                    Text("Block Video & Banner Ads")
                } icon: {
                    SettingIconBadge(systemName: "shield.lefthalf.filled", color: TubeTheme.playCrimson)
                }
            }

            Toggle(isOn: $settings.backgroundPlayEnabled) {
                Label {
                    Text("Background Audio Playback")
                } icon: {
                    SettingIconBadge(systemName: "waveform", color: TubeTheme.swissInk)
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
        .tint(TubeTheme.playCrimson)
        .listRowBackground(TubeTheme.swissCard)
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
        .tint(TubeTheme.playCrimson)
        .onChange(of: [
            settings.hideShortsEnabled,
            settings.hideOpenAppBannerEnabled,
            settings.hideCommentsEnabled
        ]) { _, _ in
            viewModel.applyLiveCSS(settings: settings)
        }
        .listRowBackground(TubeTheme.swissCard)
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
        .tint(TubeTheme.playCrimson)
        .listRowBackground(TubeTheme.swissCard)
    }

    private var statsSection: some View {
        Section("Session Telemetry") {
            HStack(spacing: 12) {
                StatTile(
                    title: "Ads Blocked",
                    value: viewModel.blockedAdsCount,
                    systemImage: "shield.fill",
                    accent: TubeTheme.playCrimson
                )
                StatTile(
                    title: "Sponsors Skipped",
                    value: viewModel.skippedSegmentsCount,
                    systemImage: "forward.fill",
                    accent: TubeTheme.swissInk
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
            .listRowBackground(TubeTheme.playCrimson)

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
            .listRowBackground(TubeTheme.swissCard)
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
            .background(color, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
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
                    .foregroundStyle(TubeTheme.swissMuted)
            }
            Text("\(value)")
                .font(.system(.title2, design: .rounded, weight: .bold))
                .foregroundStyle(TubeTheme.swissInk)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(TubeTheme.swissCard, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(TubeTheme.swissHairline, lineWidth: 1)
        )
    }
}
