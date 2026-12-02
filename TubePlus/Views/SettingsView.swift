import SwiftUI

/// Settings sheet for configuring ad blocking, SponsorBlock, PiP, background playback, and UI cleanup.
struct SettingsView: View {
    @Bindable var settings: UserSettings
    @Bindable var viewModel: PlayerViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var isClearingCache = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Label(
                            viewModel.isSignedIn ? "Google Account Connected" : "Not Signed In",
                            systemImage: viewModel.isSignedIn ? "person.crop.circle.badge.checkmark" : "person.crop.circle"
                        )
                        .foregroundStyle(viewModel.isSignedIn ? .green : .secondary)
                    }

                    if viewModel.isSignedIn {
                        Button(role: .destructive) {
                            Task {
                                await viewModel.signOutGoogle()
                                dismiss()
                            }
                        } label: {
                            Label("Sign Out of Google", systemImage: "rectangle.portrait.and.arrow.right")
                        }
                    } else {
                        Button {
                            viewModel.openGoogleSignIn()
                            dismiss()
                        } label: {
                            Label("Sign In with Google", systemImage: "person.badge.key")
                        }
                    }
                } header: {
                    Text("Account & Sync")
                } footer: {
                    Text("Your subscriptions, playlists, and watch history are synced directly with your Google account and persisted across launches.")
                }

                Section {
                    Toggle("Block Video & Banner Ads", isOn: $settings.adBlockEnabled)
                    Toggle("Background Audio Playback", isOn: $settings.backgroundPlayEnabled)
                    Toggle("Auto Picture-in-Picture", isOn: $settings.autoPiPEnabled)
                } header: {
                    Text("Playback & Ad Blocking")
                } footer: {
                    Text("Changes to ad blocking or background playback reload the player when applied.")
                }

                Section {
                    Toggle("Hide Shorts", isOn: $settings.hideShortsEnabled)
                    Toggle("Hide Open-in-App & Upsells", isOn: $settings.hideOpenAppBannerEnabled)
                    Toggle("Hide Comments", isOn: $settings.hideCommentsEnabled)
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

                Section {
                    Toggle("Enable SponsorBlock", isOn: $settings.sponsorBlockEnabled)

                    if settings.sponsorBlockEnabled {
                        ForEach(SponsorCategory.allCases) { category in
                            Toggle(
                                category.displayName,
                                isOn: Binding(
                                    get: { settings.enabledSponsorCategories.contains(category) },
                                    set: { _ in settings.toggleCategory(category) }
                                )
                            )
                        }
                    }
                } header: {
                    Text("SponsorBlock")
                } footer: {
                    Text("Automatically skips sponsored segments submitted by the SponsorBlock community.")
                }

                Section("Session Stats") {
                    LabeledContent("Ads Skipped / Blocked", value: "\(viewModel.blockedAdsCount)")
                    LabeledContent("Sponsor Segments Skipped", value: "\(viewModel.skippedSegmentsCount)")
                }

                Section {
                    Button {
                        viewModel.rebuildScriptsAndReload(settings: settings)
                        dismiss()
                    } label: {
                        Label("Apply & Reload Player", systemImage: "arrow.clockwise")
                    }

                    Button(role: .destructive) {
                        isClearingCache = true
                        Task {
                            await viewModel.clearWebCache()
                            isClearingCache = false
                        }
                    } label: {
                        Label(
                            isClearingCache ? "Clearing Cache..." : "Clear WebKit Cache & Cookies",
                            systemImage: "trash"
                        )
                    }
                    .disabled(isClearingCache)
                }
            }
            .navigationTitle("TubePlus Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
    }
}
