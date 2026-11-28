import Foundation

/// Minimal abstraction over `URLSession` to keep `USGSClient` cleanly testable without network access.
protocol HTTPTransport: Sendable {
    func data(for request: URLRequest) async throws -> (Data, URLResponse)
}

extension URLSession: HTTPTransport {}

/// Protocol for fetching real-time feeds, FDSN queries, counts, and full event details from USGS.
protocol USGSClientProtocol: Sendable {
    func fetchSummary(
        level: FeedMagnitudeLevel,
        period: FeedPeriod,
        forceRefresh: Bool
    ) async throws -> FeatureCollection

    func cachedSummary(
        level: FeedMagnitudeLevel,
        period: FeedPeriod
    ) async -> FeatureCollection?

    func queryEvents(
        _ query: FDSNQuery,
        forceRefresh: Bool
    ) async throws -> FeatureCollection

    func queryCount(_ query: FDSNQuery) async throws -> FDSNCountResponse

    func fetchEventDetail(
        url: URL,
        forceRefresh: Bool
    ) async throws -> EventDetail

    func clearCache() async

    func cacheSizeBytes() async -> Int64
}

/// Production USGS Earthquake API client backed by `URLSession` and a 60-second cadence `ResponseCache`.
final class USGSClient: USGSClientProtocol, Sendable {
    static let summaryBaseURL = "https://earthquake.usgs.gov/earthquakes/feed/v1.0/summary"
    static let fdsnBaseURL = "https://earthquake.usgs.gov/fdsnws/event/1"

    private let transport: HTTPTransport
    private let cache: ResponseCache
    private let requestTimeout: TimeInterval

    init(
        transport: HTTPTransport = USGSClient.makeDefaultSession(),
        cache: ResponseCache = ResponseCache(),
        requestTimeout: TimeInterval = 20
    ) {
        self.transport = transport
        self.cache = cache
        self.requestTimeout = requestTimeout
    }

    // MARK: - URL Builders

    static func summaryURL(level: FeedMagnitudeLevel, period: FeedPeriod) -> URL? {
        URL(string: "\(summaryBaseURL)/\(level.rawValue)_\(period.rawValue).geojson")
    }

    static func fdsnQueryURL(for query: FDSNQuery) -> URL? {
        guard var components = URLComponents(string: "\(fdsnBaseURL)/query") else {
            return nil
        }
        components.queryItems = query.queryItems(includeFormatAndOrder: true)
        return components.url
    }

    static func fdsnCountURL(for query: FDSNQuery) -> URL? {
        guard var components = URLComponents(string: "\(fdsnBaseURL)/count") else {
            return nil
        }
        components.queryItems = query.queryItems(includeFormatAndOrder: false)
        return components.url
    }

    // MARK: - USGSClientProtocol

    func fetchSummary(
        level: FeedMagnitudeLevel,
        period: FeedPeriod,
        forceRefresh: Bool = false
    ) async throws -> FeatureCollection {
        guard let url = Self.summaryURL(level: level, period: period) else {
            throw APIError.invalidURL
        }
        // Summary feeds never poll more often than the cache's 60-second cadence.
        _ = forceRefresh
        let data = try await fetchData(from: url, cacheKey: url.absoluteString, respectCadence: true)
        return try decode(FeatureCollection.self, from: data)
    }

    func cachedSummary(
        level: FeedMagnitudeLevel,
        period: FeedPeriod
    ) async -> FeatureCollection? {
        guard let url = Self.summaryURL(level: level, period: period),
              let entry = await cache.staleData(forKey: url.absoluteString) else {
            return nil
        }
        return try? decode(FeatureCollection.self, from: entry.data)
    }

    func queryEvents(
        _ query: FDSNQuery,
        forceRefresh: Bool = false
    ) async throws -> FeatureCollection {
        guard let url = Self.fdsnQueryURL(for: query) else {
            throw APIError.invalidURL
        }
        let data = try await fetchData(
            from: url,
            cacheKey: url.absoluteString,
            respectCadence: !forceRefresh
        )
        return try decode(FeatureCollection.self, from: data)
    }

    func queryCount(_ query: FDSNQuery) async throws -> FDSNCountResponse {
        guard let url = Self.fdsnCountURL(for: query) else {
            throw APIError.invalidURL
        }
        let data = try await fetchData(from: url, cacheKey: url.absoluteString, respectCadence: true)
        return try decode(FDSNCountResponse.self, from: data)
    }

    func fetchEventDetail(
        url: URL,
        forceRefresh: Bool = false
    ) async throws -> EventDetail {
        let data = try await fetchData(
            from: url,
            cacheKey: url.absoluteString,
            respectCadence: !forceRefresh
        )
        return try decode(EventDetail.self, from: data)
    }

    func clearCache() async {
        await cache.clearAll()
    }

    func cacheSizeBytes() async -> Int64 {
        await cache.diskSizeBytes()
    }

    // MARK: - Private Networking

    private func fetchData(
        from url: URL,
        cacheKey: String,
        respectCadence: Bool
    ) async throws -> Data {
        if respectCadence, let fresh = await cache.freshData(forKey: cacheKey) {
            return fresh
        }

        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: requestTimeout)
        request.setValue("application/geo+json, application/json", forHTTPHeaderField: "Accept")
        request.setValue("Quake-iOS/1.0 (USGS Earthquake Client)", forHTTPHeaderField: "User-Agent")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await transport.data(for: request)
        } catch {
            throw APIError.map(error)
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            throw APIError.unknown("Received a non-HTTP response from USGS.")
        }

        switch httpResponse.statusCode {
        case 200...299:
            await cache.store(data, forKey: cacheKey)
            return data
        case 429:
            throw APIError.rateLimited
        default:
            throw APIError.httpStatus(httpResponse.statusCode)
        }
    }

    private func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw APIError.decodingFailed(error.localizedDescription)
        }
    }

    static func makeDefaultSession() -> URLSession {
        let configuration = URLSessionConfiguration.default
        configuration.waitsForConnectivity = false
        configuration.timeoutIntervalForRequest = 20
        configuration.timeoutIntervalForResource = 45
        return URLSession(configuration: configuration)
    }
}
