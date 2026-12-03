import SwiftUI

/// Displays local, offline-persisted playlists with creation, deletion, and direct playback.
struct PlaylistsView: View {
    @Bindable var viewModel: PlayerViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var showingNewPlaylistAlert = false
    @State private var newPlaylistName = ""

    private let crimson = Color(red: 0.95, green: 0.14, blue: 0.18)

    var body: some View {
        NavigationStack {
            Group {
                if viewModel.playlistStore.playlists.isEmpty {
                    ContentUnavailableView {
                        Label("No Local Playlists", systemImage: "music.note.list")
                    } description: {
                        Text("Create playlists without signing in to Google. Save videos from the player menu anytime.")
                    } actions: {
                        Button("Create Playlist") {
                            newPlaylistName = ""
                            showingNewPlaylistAlert = true
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(crimson)
                    }
                } else {
                    List {
                        ForEach(viewModel.playlistStore.playlists) { playlist in
                            NavigationLink {
                                PlaylistDetailView(
                                    playlistID: playlist.id,
                                    viewModel: viewModel,
                                    dismissParent: { dismiss() }
                                )
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "music.note.list")
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundStyle(.white)
                                        .frame(width: 40, height: 40)
                                        .background(crimson.gradient, in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(playlist.name)
                                            .font(.subheadline.weight(.semibold))
                                        Text("\(playlist.videos.count) videos")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .padding(.vertical, 2)
                            }
                            .listRowBackground(Color(white: 0.11))
                        }
                        .onDelete { indexSet in
                            for index in indexSet {
                                let id = viewModel.playlistStore.playlists[index].id
                                viewModel.playlistStore.deletePlaylist(id: id)
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                    .scrollContentBackground(.hidden)
                }
            }
            .background(Color(white: 0.05).ignoresSafeArea())
            .navigationTitle("Local Playlists")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("New Playlist", systemImage: "plus") {
                        newPlaylistName = ""
                        showingNewPlaylistAlert = true
                    }
                }
            }
            .alert("New Playlist", isPresented: $showingNewPlaylistAlert) {
                TextField("Playlist name", text: $newPlaylistName)
                Button("Cancel", role: .cancel) {}
                Button("Create") {
                    viewModel.playlistStore.createPlaylist(name: newPlaylistName)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

private struct PlaylistDetailView: View {
    let playlistID: UUID
    @Bindable var viewModel: PlayerViewModel
    let dismissParent: () -> Void

    private var playlist: LocalPlaylist? {
        viewModel.playlistStore.playlists.first { $0.id == playlistID }
    }

    var body: some View {
        Group {
            if let playlist, !playlist.videos.isEmpty {
                List {
                    ForEach(playlist.videos) { video in
                        Button {
                            viewModel.playVideo(video, in: playlist)
                            dismissParent()
                        } label: {
                            HStack(spacing: 12) {
                                AsyncImage(url: video.thumbnailURL) { phase in
                                    switch phase {
                                    case let .success(image):
                                        image.resizable().scaledToFill()
                                    default:
                                        Color(white: 0.18)
                                            .overlay(
                                                Image(systemName: "play.rectangle.fill")
                                                    .foregroundStyle(.secondary)
                                            )
                                    }
                                }
                                .frame(width: 88, height: 50)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(video.title)
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(.white)
                                        .lineLimit(2)
                                    Text(video.id)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                        .listRowBackground(Color(white: 0.11))
                    }
                    .onDelete { indexSet in
                        for index in indexSet {
                            let videoID = playlist.videos[index].id
                            viewModel.playlistStore.removeVideo(videoID: videoID, from: playlist.id)
                        }
                    }
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
            } else {
                ContentUnavailableView(
                    "Empty Playlist",
                    systemImage: "play.square.stack",
                    description: Text("Open any video and choose \"Save to Playlist\" from the Quick Actions menu.")
                )
            }
        }
        .background(Color(white: 0.05).ignoresSafeArea())
        .navigationTitle(playlist?.name ?? "Playlist")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Quick picker sheet to save the currently playing video to an existing or newly created local playlist.
struct SaveToPlaylistSheet: View {
    @Bindable var viewModel: PlayerViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var newName = ""

    private let crimson = Color(red: 0.95, green: 0.14, blue: 0.18)

    var body: some View {
        NavigationStack {
            List {
                Section("Create & Save") {
                    HStack {
                        TextField("New playlist name...", text: $newName)
                        Button("Save") {
                            if let created = viewModel.playlistStore.createPlaylist(name: newName) {
                                viewModel.saveCurrentVideo(to: created.id)
                                dismiss()
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(crimson)
                        .controlSize(.small)
                        .disabled(newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    .listRowBackground(Color(white: 0.11))
                }

                if !viewModel.playlistStore.playlists.isEmpty {
                    Section("Existing Playlists") {
                        ForEach(viewModel.playlistStore.playlists) { playlist in
                            Button {
                                viewModel.saveCurrentVideo(to: playlist.id)
                                dismiss()
                            } label: {
                                HStack {
                                    Label(playlist.name, systemImage: "music.note.list")
                                        .foregroundStyle(.white)
                                    Spacer()
                                    Text("\(playlist.videos.count)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .listRowBackground(Color(white: 0.11))
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Color(white: 0.05).ignoresSafeArea())
            .navigationTitle("Save to Playlist")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
