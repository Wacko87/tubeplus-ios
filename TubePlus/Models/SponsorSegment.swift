import Foundation

/// Represents a single SponsorBlock skip segment returned by the SponsorBlock API.
struct SponsorSegment: Codable, Identifiable, Sendable, Equatable {
    let uuid: String
    let segment: [Double]
    let category: SponsorCategory
    let actionType: String
    let videoDuration: Double?

    var id: String { uuid }

    /// Start timestamp in seconds.
    var startTime: Double {
        segment.first ?? 0
    }

    /// End timestamp in seconds.
    var endTime: Double {
        segment.count > 1 ? segment[1] : 0
    }

    /// Duration of the segment in seconds.
    var duration: Double {
        max(0, endTime - startTime)
    }

    enum CodingKeys: String, CodingKey {
        case uuid = "UUID"
        case segment
        case category
        case actionType
        case videoDuration
    }
}

/// Supported SponsorBlock segment categories.
enum SponsorCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case sponsor
    case selfpromo
    case interaction
    case intro
    case outro
    case preview
    case musicOfftopic = "music_offtopic"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .sponsor:
            return "Sponsor"
        case .selfpromo:
            return "Self-Promotion"
        case .interaction:
            return "Interaction Reminder"
        case .intro:
            return "Intermission / Intro"
        case .outro:
            return "Endcards / Credits"
        case .preview:
            return "Preview / Recap"
        case .musicOfftopic:
            return "Non-Music Section"
        }
    }
}
