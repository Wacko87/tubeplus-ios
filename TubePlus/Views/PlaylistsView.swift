import SwiftUI

/// Cinema-grid local playlist library using pure OLED black, midnight obsidian cards, and type-safe navigation.
struct PlaylistsView: View {
    @Bindable var viewModel: PlayerViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var showingNewPlaylistAlert = false
    @State private var newPlaylistName = ""

    private let columns = [
        GridItem(.flexible(), spacing: 14),
        GridItem(.flexible(), spacing: 14)
    ]

    var body: some View {
        NavigationStack {
            Group {
                if viewModel.playlistStore.playlists.isEmpty {
                    ContentUnavailableView {
                        Label("No Local Playlists", systemImage: "music.note.list")
                    } description: {
                        Text("Create offline playlists without signing in to Google.")
                    } actions: {
                        Button("Create Playlist") {
                            newPlaylistName = ""
                            showingNewPlaylistAlert = true
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(TubeTheme.playCrimson)
                    }
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 16) {
                            ForEach(viewModel.playlistStore.playlists) { playlist in
                                NavigationLink(value: playlist.id) {
                                    PlaylistCinemaCard(playlist: playlist)
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button("Delete Playlist", role: .destructive) {
                                        viewModel.playlistStore.deletePlaylist(id: playlist.id)
                                    }
                                }
                            }
                        }
                        .padding(16)
                    }
                }
            }
            .background(TubeTheme.oledBlack.ignoresSafeArea())
            .navigationTitle("Local Playlists")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: UUID.self) { playlistID in
                PlaylistDetailView(
                    playlistID: playlistID,
                    viewModel: viewModel,
                    dismissParent: { dismiss() }
                )
            }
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

private struct PlaylistCinemaCard: View {
    let playlist: LocalPlaylist

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack(alignment: .bottomTrailing) {
                if let coverURL = playlist.videos.first?.thumbnailURL {
                    AsyncImage(url: coverURL) { phase in
                        switch phase {
                        case let .success(image):
                            image.resizable().scaledToFill()
                        default:
                            placeholderCover
                        }
                    }
                } else {
                    placeholderCover
                }

                Text("\(playlist.videos.count)")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(TubeTheme.iceText)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(TubeTheme.oledBlack.opacity(0.75), in: Capsule())
                    .padding(8)
            }
            .frame(height: 102)
            .frame(maxWidth: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(playlist.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(TubeTheme.iceText)
                    .lineLimit(1)
                Text(playlist.videos.count == 1 ? "1 video" : "\(playlist.videos.count) videos")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 4)
            .padding(.bottom, 4)
        }
        .padding(8)
        .background(TubeTheme.cinemaSurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(TubeTheme.iceText.opacity(0.08), lineWidth: 0.75)
        )
    }

    private var placeholderCover: some View {
        LinearGradient(
            colors: [TubeTheme.midnightAccent, TubeTheme.cinemaSurface],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .overlay(
            Image(systemName: "play.fill")
                .font(.title2)
                .foregroundStyle(TubeTheme.playCrimson.opacity(0.85))
        )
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
                    Section {
                        Button {
                            if let first = playlist.videos.first {
                                viewModel.playVideo(first, in: playlist)
                                dismissParent()
                            }
                        } label: {
                            HStack {
                                Spacer()
                                Label("Play All (\(playlist.videos.count))", systemImage: "play.fill")
                                    .font(.subheadline.weight(.bold))
                                Spacer()
                            }
                            .padding(.vertical, 4)
                        }
                        .foregroundStyle(TubeTheme.iceText)
                        .listRowBackground(TubeTheme.playCrimson)
                    }

                    Section {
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
                                            TubeTheme.midnightAccent
                                                .overlay(
                                                    Image(systemName: "play.rectangle.fill")
                                                        .foregroundStyle(.secondary)
                                                )
                                        }
                                    }
                                    .frame(width: 96, height: 54)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(video.title)
                                            .font(.subheadline.weight(.medium))
                                            .foregroundStyle(TubeTheme.iceText)
                                            .lineLimit(2)
                                        Text(video.id)
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .padding(.vertical, 2)
                            }
                            .listRowBackground(TubeTheme.cinemaSurface)
                        }
                        .onDelete { indexSet in
                            for index in indexSet {
                                let videoID = playlist.videos[index].id
                                viewModel.playlistStore.removeVideo(videoID: videoID, from: playlist.id)
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
            } else {
                ContentUnavailableView(
                    "Empty Playlist",
                    systemImage: "play.square.stack",
                    description: Text("Open any video and tap Save to add it here.")
                )
            }
        }
        .background(TubeTheme.oledBlack.ignoresSafeArea())
        .navigationTitle(playlist?.name ?? "Playlist")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Quick picker sheet to save the currently playing video to an existing or newly created local playlist.
struct SaveToPlaylistSheet: View {
    @Bindable var viewModel: PlayerViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var newName = ""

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
                        .tint(TubeTheme.playCrimson)
                        .controlSize(.small)
                        .disabled(newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    .listRowBackground(TubeTheme.cinemaSurface)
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
                                        .foregroundStyle(TubeTheme.iceText)
                                    Spacer()
                                    Text("\(playlist.videos.count)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .listRowBackground(TubeTheme.cinemaSurface)
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(TubeTheme.oledBlack.ignoresSafeArea())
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
