import Foundation

/// A YouTube video saved locally inside a user-created playlist without requiring a Google account.
struct SavedVideo: Codable, Identifiable, Equatable, Hashable, Sendable {
    let id: String
    let title: String
    let addedAt: Date

    var watchURL: URL? {
        URL(string: "https://m.youtube.com/watch?v=\(id)")
    }

    var thumbnailURL: URL? {
        URL(string: "https://i.ytimg.com/vi/\(id)/hqdefault.jpg")
    }

    init(id: String, title: String, addedAt: Date = Date()) {
        self.id = id
        self.title = Self.cleanedTitle(title)
        self.addedAt = addedAt
    }

    private static func cleanedTitle(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasSuffix(" - YouTube") {
            return String(trimmed.dropLast(" - YouTube".count))
        }
        return trimmed.isEmpty ? "YouTube Video" : trimmed
    }
}

/// A local, offline-persisted playlist of YouTube videos.
struct LocalPlaylist: Codable, Identifiable, Equatable, Hashable, Sendable {
    let id: UUID
    var name: String
    let createdAt: Date
    var videos: [SavedVideo]

    init(id: UUID = UUID(), name: String, createdAt: Date = Date(), videos: [SavedVideo] = []) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.videos = videos
    }
}
