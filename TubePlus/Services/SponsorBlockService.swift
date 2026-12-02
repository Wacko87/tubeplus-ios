import Foundation

/// Fetches and caches SponsorBlock skip segments from the public SponsorBlock API.
actor SponsorBlockService {
    private let session: URLSession
    private var cache: [String: [SponsorSegment]] = [:]
    private var cacheOrder: [String] = []
    private var inFlightTasks: [String: Task<[SponsorSegment], Never>] = [:]
    private let maxCacheEntries = 100
    private let baseURL = URL(string: "https://sponsor.ajay.app/api/skipSegments")!

    init(session: URLSession = .shared) {
        self.session = session
    }

    /// Fetches sponsor segments for a given YouTube video ID and category set, deduplicating concurrent calls.
    func fetchSegments(
        for videoID: String,
        categories: Set<SponsorCategory>
    ) async -> [SponsorSegment] {
        guard !videoID.isEmpty, !categories.isEmpty else { return [] }

        let sortedCategories = categories.map(\.rawValue).sorted()
        let cacheKey = "\(videoID):\(sortedCategories.joined(separator: ","))"
        if let cached = cache[cacheKey] {
            return cached
        }

        if let existingTask = inFlightTasks[cacheKey] {
            return await existingTask.value
        }

        let task = Task<[SponsorSegment], Never> { [weak self] in
            guard let self else { return [] }
            return await self.performFetch(videoID: videoID, sortedCategories: sortedCategories, cacheKey: cacheKey)
        }
        inFlightTasks[cacheKey] = task
        let result = await task.value
        inFlightTasks.removeValue(forKey: cacheKey)
        return result
    }

    /// Builds the SponsorBlock API URL with JSON-encoded categories query parameter.
    func buildURL(videoID: String, categories: [String]) -> URL? {
        guard let categoriesData = try? JSONEncoder().encode(categories),
              let categoriesJSON = String(data: categoriesData, encoding: .utf8) else {
            return nil
        }

        var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)
        components?.queryItems = [
            URLQueryItem(name: "videoID", value: videoID),
            URLQueryItem(name: "categories", value: categoriesJSON)
        ]
        return components?.url
    }

    func clearCache() {
        cache.removeAll()
        cacheOrder.removeAll()
        for task in inFlightTasks.values {
            task.cancel()
        }
        inFlightTasks.removeAll()
    }

    private func performFetch(
        videoID: String,
        sortedCategories: [String],
        cacheKey: String
    ) async -> [SponsorSegment] {
        guard let requestURL = buildURL(videoID: videoID, categories: sortedCategories) else {
            return []
        }

        var request = URLRequest(url: requestURL)
        request.timeoutInterval = 6
        request.setValue("TubePlus/1.0", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await session.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse else { return [] }
            if httpResponse.statusCode == 404 {
                storeInCache([], forKey: cacheKey)
                return []
            }
            guard (200...299).contains(httpResponse.statusCode) else {
                return []
            }

            let decoded = try JSONDecoder().decode([SponsorSegment].self, from: data)
            let filtered = decoded.filter { $0.duration > 0.25 }
            storeInCache(filtered, forKey: cacheKey)
            return filtered
        } catch {
            return []
        }
    }

    private func storeInCache(_ segments: [SponsorSegment], forKey key: String) {
        if cache[key] == nil {
            if cacheOrder.count >= maxCacheEntries, let oldest = cacheOrder.first {
                cacheOrder.removeFirst()
                cache.removeValue(forKey: oldest)
            }
            cacheOrder.append(key)
        }
        cache[key] = segments
    }
}
