import Foundation

/// Extracts YouTube video identifiers and normalizes YouTube URLs.
enum YouTubeURLParser: Sendable {
    static let homeURL = URL(string: "https://m.youtube.com")!
    static let googleSignInURL = URL(
        string: "https://accounts.google.com/ServiceLogin?service=youtube&continue=https://m.youtube.com"
    )!
    static let safariMobileUserAgent =
        "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"

    /// Returns true if the URL belongs to a Google/YouTube authentication or consent flow.
    static func isAuthURL(_ url: URL) -> Bool {
        guard let host = url.host()?.lowercased() else { return false }
        return host == "accounts.google.com"
            || host == "accounts.youtube.com"
            || host == "myaccount.google.com"
            || host == "consent.google.com"
            || host == "consent.youtube.com"
    }

    /// Extracts an 11-character YouTube video ID from standard watch, short, embed, or youtu.be URLs.
    static func extractVideoID(from url: URL) -> String? {
        guard let host = url.host()?.lowercased() else { return nil }

        if host == "youtu.be" || host == "www.youtu.be" {
            let candidate = url.pathComponents.dropFirst().first
            return isValidVideoID(candidate) ? candidate : nil
        }

        guard host.contains("youtube.com") || host.contains("youtube-nocookie.com") else {
            return nil
        }

        if let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
           let queryItem = components.queryItems?.first(where: { $0.name == "v" }),
           isValidVideoID(queryItem.value) {
            return queryItem.value
        }

        let pathParts = url.pathComponents.filter { $0 != "/" }
        if pathParts.count >= 2, ["shorts", "embed", "live", "v"].contains(pathParts[0]) {
            let candidate = pathParts[1]
            return isValidVideoID(candidate) ? candidate : nil
        }

        return nil
    }

    /// Converts a YouTube Shorts URL into a standard mobile watch URL when Shorts hiding is enabled.
    static func convertShortsToWatchURL(_ url: URL) -> URL? {
        guard let host = url.host()?.lowercased(), host.contains("youtube.com") else {
            return nil
        }
        let pathParts = url.pathComponents.filter { $0 != "/" }
        guard pathParts.count >= 2, pathParts[0] == "shorts", isValidVideoID(pathParts[1]) else {
            return nil
        }
        return URL(string: "https://m.youtube.com/watch?v=\(pathParts[1])")
    }

    /// Normalizes incoming deep links (`tubeplus://...`) or pasted YouTube URLs into a mobile watch URL.
    static func parseIncomingURL(_ url: URL) -> URL? {
        if url.scheme?.lowercased() == "tubeplus" {
            let normalized = url.absoluteString.replacingOccurrences(
                of: "tubeplus://",
                with: "https://m.youtube.com/",
                options: [.anchored, .caseInsensitive]
            )
            if let httpsURL = URL(string: normalized),
               let videoID = extractVideoID(from: httpsURL) {
                return URL(string: "https://m.youtube.com/watch?v=\(videoID)")
            }
            if let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
               let v = components.queryItems?.first(where: { $0.name == "v" })?.value,
               isValidVideoID(v) {
                return URL(string: "https://m.youtube.com/watch?v=\(v)")
            }
            return nil
        }

        if let videoID = extractVideoID(from: url) {
            return URL(string: "https://m.youtube.com/watch?v=\(videoID)")
        }
        return nil
    }

    private static func isValidVideoID(_ id: String?) -> Bool {
        guard let id, id.count == 11 else { return false }
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        return id.unicodeScalars.allSatisfy { allowed.contains($0) }
    }
}
