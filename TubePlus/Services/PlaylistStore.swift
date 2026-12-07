import Foundation
import OSLog

/// Persists local playlists to Application Support as JSON without requiring Google authentication.
@MainActor
@Observable
final class PlaylistStore {
    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "com.example.tubeplus", category: "PlaylistStore")
    private(set) var playlists: [LocalPlaylist] = []
    private let storageURL: URL

    init(storageURL: URL? = nil) {
        if let storageURL {
            self.storageURL = storageURL
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL.temporaryDirectory
            let folder = appSupport.appendingPathComponent("TubePlus", isDirectory: true)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            self.storageURL = folder.appendingPathComponent("playlists.json")
        }
        load()
    }

    @discardableResult
    func createPlaylist(name: String) -> LocalPlaylist? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let playlist = LocalPlaylist(name: trimmed)
        playlists.insert(playlist, at: 0)
        save()
        return playlist
    }

    func deletePlaylist(id: UUID) {
        playlists.removeAll { $0.id == id }
        save()
    }

    func renamePlaylist(id: UUID, newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let index = playlists.firstIndex(where: { $0.id == id }) else { return }
        playlists[index].name = trimmed
        save()
    }

    func addVideo(_ video: SavedVideo, to playlistID: UUID) {
        guard let index = playlists.firstIndex(where: { $0.id == playlistID }) else { return }
        if !playlists[index].videos.contains(where: { $0.id == video.id }) {
            playlists[index].videos.append(video)
            save()
        }
    }

    func removeVideo(videoID: String, from playlistID: UUID) {
        guard let index = playlists.firstIndex(where: { $0.id == playlistID }) else { return }
        playlists[index].videos.removeAll { $0.id == videoID }
        save()
    }

    private func load() {
        guard FileManager.default.fileExists(atPath: storageURL.path) else { return }
        do {
            let data = try Data(contentsOf: storageURL)
            playlists = try JSONDecoder().decode([LocalPlaylist].self, from: data)
        } catch {
            Self.logger.error("Failed to load playlists: \(error.localizedDescription)")
        }
    }

    private func save() {
        do {
            let data = try JSONEncoder().encode(playlists)
            try data.write(to: storageURL, options: .atomic)
        } catch {
            Self.logger.error("Failed to save playlists: \(error.localizedDescription)")
        }
    }
}
