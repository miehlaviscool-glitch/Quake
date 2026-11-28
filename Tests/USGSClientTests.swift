import XCTest
@testable import Quake

private actor MockTransport: HTTPTransport {
    private var handler: @Sendable (URLRequest) throws -> (Data, URLResponse)
    private(set) var requestCount = 0
    private(set) var lastRequest: URLRequest?

    init(handler: @escaping @Sendable (URLRequest) throws -> (Data, URLResponse)) {
        self.handler = handler
    }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        requestCount += 1
        lastRequest = request
        return try handler(request)
    }
}

private final class MutableClock: @unchecked Sendable {
    private let lock = NSLock()
    private var currentDate: Date

    init(_ start: Date) {
        self.currentDate = start
    }

    var now: Date {
        lock.lock()
        defer { lock.unlock() }
        return currentDate
    }

    func advance(by seconds: TimeInterval) {
        lock.lock()
        currentDate = currentDate.addingTimeInterval(seconds)
        lock.unlock()
    }
}

final class USGSClientTests: XCTestCase {
    private var tempCacheDir: URL!

    override func setUpWithError() throws {
        tempCacheDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("QuakeClientTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempCacheDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let tempCacheDir {
            try? FileManager.default.removeItem(at: tempCacheDir)
        }
    }

    private func fixtureData(_ name: String, ext: String) throws -> Data {
        let bundle = Bundle(for: Self.self)
        guard let url = bundle.url(forResource: name, withExtension: ext) else {
            throw APIError.invalidURL
        }
        return try Data(contentsOf: url)
    }

    func testSummaryURLConstruction() {
        XCTAssertEqual(
            USGSClient.summaryURL(level: .m4_5, period: .week)?.absoluteString,
            "https://earthquake.usgs.gov/earthquakes/feed/v1.0/summary/4.5_week.geojson"
        )
        XCTAssertEqual(
            USGSClient.summaryURL(level: .significant, period: .month)?.absoluteString,
            "https://earthquake.usgs.gov/earthquakes/feed/v1.0/summary/significant_month.geojson"
        )
        XCTAssertEqual(
            USGSClient.summaryURL(level: .all, period: .hour)?.absoluteString,
            "https://earthquake.usgs.gov/earthquakes/feed/v1.0/summary/all_hour.geojson"
        )
    }

    func testFDSNQueryAndCountURLConstruction() {
        let start = Date(timeIntervalSince1970: 1_732_000_000)
        let end = Date(timeIntervalSince1970: 1_732_800_000)
        let query = FDSNQuery(
            startTime: start,
            endTime: end,
            minMagnitude: 2.5,
            maxMagnitude: 7.0,
            minDepthKm: 5.0,
            maxDepthKm: 100.0,
            latitude: 37.7749,
            longitude: -122.4194,
            maxRadiusKm: 250.0,
            orderBy: .magnitude,
            limit: 150
        )

        let queryURL = USGSClient.fdsnQueryURL(for: query)
        let items = URLComponents(url: queryURL!, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let map = Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })

        XCTAssertEqual(map["format"], "geojson")
        XCTAssertEqual(map["minmagnitude"], "2.5")
        XCTAssertEqual(map["maxmagnitude"], "7.0")
        XCTAssertEqual(map["mindepth"], "5.0")
        XCTAssertEqual(map["maxdepth"], "100.0")
        XCTAssertEqual(map["latitude"], "37.77490")
        XCTAssertEqual(map["longitude"], "-122.41940")
        XCTAssertEqual(map["maxradiuskm"], "250.0")
        XCTAssertEqual(map["orderby"], "magnitude")
        XCTAssertEqual(map["limit"], "150")
        XCTAssertNotNil(map["starttime"])
        XCTAssertNotNil(map["endtime"])

        let countURL = USGSClient.fdsnCountURL(for: query)
        let countItems = URLComponents(url: countURL!, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let countMap = Dictionary(uniqueKeysWithValues: countItems.map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(countURL?.path, "/fdsnws/event/1/count")
        XCTAssertEqual(countMap["format"], "geojson")
        XCTAssertNil(countMap["orderby"])
        XCTAssertNil(countMap["limit"])
    }

    func testSummaryRespects60SecondPollCadenceAndDiskCachePersists() async throws {
        let payload = try fixtureData("summary_sample", ext: "geojson")
        let clock = MutableClock(Date(timeIntervalSince1970: 1_732_800_000))
        let transport = MockTransport { request in
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: nil
            )!
            return (payload, response)
        }

        let cache = ResponseCache(
            diskDirectory: tempCacheDir,
            minimumRefreshInterval: 60,
            nowProvider: { clock.now }
        )
        let client = USGSClient(transport: transport, cache: cache)

        // First call hits network
        let first = try await client.fetchSummary(level: .all, period: .day, forceRefresh: false)
        XCTAssertEqual(first.features.count, 3)
        let countAfterFirst = await transport.requestCount
        XCTAssertEqual(countAfterFirst, 1)

        // Second call 30 seconds later (even with forceRefresh) is served from cache
        clock.advance(by: 30)
        let second = try await client.fetchSummary(level: .all, period: .day, forceRefresh: true)
        XCTAssertEqual(second.features.count, 3)
        let countAfterSecond = await transport.requestCount
        XCTAssertEqual(countAfterSecond, 1)

        // New cache instance reading same disk directory still serves fresh disk cache
        let coldCache = ResponseCache(
            diskDirectory: tempCacheDir,
            minimumRefreshInterval: 60,
            nowProvider: { clock.now }
        )
        let coldClient = USGSClient(transport: transport, cache: coldCache)
        let fromDisk = try await coldClient.fetchSummary(level: .all, period: .day, forceRefresh: false)
        XCTAssertEqual(fromDisk.features.count, 3)
        let countAfterDisk = await transport.requestCount
        XCTAssertEqual(countAfterDisk, 1)

        // After 61 seconds total, network is queried again
        clock.advance(by: 31)
        _ = try await client.fetchSummary(level: .all, period: .day, forceRefresh: false)
        let countAfterExpiry = await transport.requestCount
        XCTAssertEqual(countAfterExpiry, 2)

        // Clear cache resets disk usage to zero
        await client.clearCache()
        let bytes = await client.cacheSizeBytes()
        XCTAssertEqual(bytes, 0)
    }

    func testFDSNQueryCountAndEventDetailFetching() async throws {
        let summaryData = try fixtureData("summary_sample", ext: "geojson")
        let countData = try fixtureData("fdsn_count_sample", ext: "json")
        let detailData = try fixtureData("event_detail_sample", ext: "geojson")

        let transport = MockTransport { request in
            let url = request.url!
            let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
            if url.path.contains("/count") {
                return (countData, response)
            } else if url.path.contains("/detail/") {
                return (detailData, response)
            } else {
                return (summaryData, response)
            }
        }

        let cache = ResponseCache(diskDirectory: tempCacheDir)
        let client = USGSClient(transport: transport, cache: cache)

        let count = try await client.queryCount(FDSNQuery(minMagnitude: 4.0))
        XCTAssertEqual(count.count, 42)

        let events = try await client.queryEvents(FDSNQuery(minMagnitude: 4.0), forceRefresh: false)
        XCTAssertEqual(events.features.count, 3)

        let detailURL = URL(string: "https://earthquake.usgs.gov/earthquakes/feed/v1.0/detail/nc75000001.geojson")!
        let detail = try await client.fetchEventDetail(url: detailURL, forceRefresh: false)
        XCTAssertEqual(detail.id, "nc75000001")
        XCTAssertTrue(detail.hasShakeMap)
    }

    func testTypedAPIErrors() async {
        // HTTP 429 rate limited
        let rateLimitTransport = MockTransport { request in
            let response = HTTPURLResponse(url: request.url!, statusCode: 429, httpVersion: nil, headerFields: nil)!
            return (Data(), response)
        }
        let rateClient = USGSClient(transport: rateLimitTransport, cache: ResponseCache(diskDirectory: tempCacheDir))
        do {
            _ = try await rateClient.fetchSummary(level: .all, period: .hour, forceRefresh: false)
            XCTFail("Expected rateLimited error")
        } catch let error as APIError {
            XCTAssertEqual(error, .rateLimited)
            XCTAssertTrue(error.isRetryable)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }

        // HTTP 503 server error
        let serverErrorTransport = MockTransport { request in
            let response = HTTPURLResponse(url: request.url!, statusCode: 503, httpVersion: nil, headerFields: nil)!
            return (Data(), response)
        }
        let serverClient = USGSClient(transport: serverErrorTransport, cache: ResponseCache(diskDirectory: tempCacheDir))
        do {
            _ = try await serverClient.fetchSummary(level: .m2_5, period: .day, forceRefresh: false)
            XCTFail("Expected httpStatus(503)")
        } catch let error as APIError {
            XCTAssertEqual(error, .httpStatus(503))
            XCTAssertTrue(error.isRetryable)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }

        // Offline URLError
        let offlineTransport = MockTransport { _ in
            throw URLError(.notConnectedToInternet)
        }
        let offlineClient = USGSClient(transport: offlineTransport, cache: ResponseCache(diskDirectory: tempCacheDir))
        do {
            _ = try await offlineClient.fetchSummary(level: .m4_5, period: .day, forceRefresh: false)
            XCTFail("Expected networkUnavailable")
        } catch let error as APIError {
            XCTAssertEqual(error, .networkUnavailable)
            XCTAssertTrue(error.isRetryable)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }

        // Malformed JSON -> decodingFailed
        let badJSONTransport = MockTransport { request in
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (Data("not-json".utf8), response)
        }
        let badJSONClient = USGSClient(transport: badJSONTransport, cache: ResponseCache(diskDirectory: tempCacheDir))
        do {
            _ = try await badJSONClient.fetchSummary(level: .significant, period: .week, forceRefresh: false)
            XCTFail("Expected decodingFailed")
        } catch let error as APIError {
            if case .decodingFailed = error {
                XCTAssertFalse(error.isRetryable)
            } else {
                XCTFail("Expected decodingFailed, got \(error)")
            }
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }
}
