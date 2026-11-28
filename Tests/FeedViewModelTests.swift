import XCTest
@testable import Quake

private actor MockUSGSClient: USGSClientProtocol {
    var summaryResult: Result<FeatureCollection, Error>
    var cachedResult: FeatureCollection?
    private(set) var lastRequestedLevel: FeedMagnitudeLevel?
    private(set) var lastRequestedPeriod: FeedPeriod?
    private(set) var fetchCount = 0

    init(
        summaryResult: Result<FeatureCollection, Error>,
        cachedResult: FeatureCollection? = nil
    ) {
        self.summaryResult = summaryResult
        self.cachedResult = cachedResult
    }

    func setSummaryResult(_ result: Result<FeatureCollection, Error>) {
        self.summaryResult = result
    }

    func fetchSummary(
        level: FeedMagnitudeLevel,
        period: FeedPeriod,
        forceRefresh: Bool
    ) async throws -> FeatureCollection {
        lastRequestedLevel = level
        lastRequestedPeriod = period
        fetchCount += 1
        return try summaryResult.get()
    }

    func cachedSummary(level: FeedMagnitudeLevel, period: FeedPeriod) async -> FeatureCollection? {
        cachedResult
    }

    func queryEvents(_ query: FDSNQuery, forceRefresh: Bool) async throws -> FeatureCollection {
        try summaryResult.get()
    }

    func queryCount(_ query: FDSNQuery) async throws -> FDSNCountResponse {
        FDSNCountResponse(count: 0, maxAllowed: 20000)
    }

    func fetchEventDetail(url: URL, forceRefresh: Bool) async throws -> EventDetail {
        throw APIError.invalidURL
    }

    func clearCache() async {}

    func cacheSizeBytes() async -> Int64 { 0 }
}

@MainActor
final class FeedViewModelTests: XCTestCase {
    private func sampleFeature(id: String, mag: Double?, timeMs: Int64, place: String?) -> Feature {
        Feature(
            id: id,
            type: "Feature",
            properties: Properties(
                mag: mag,
                place: place,
                time: timeMs,
                updated: timeMs,
                tz: nil,
                url: nil,
                detail: nil,
                felt: nil,
                cdi: nil,
                mmi: nil,
                alert: nil,
                status: "reviewed",
                tsunami: 0,
                sig: 100,
                net: "us",
                code: id,
                ids: nil,
                sources: nil,
                types: nil,
                nst: nil,
                dmin: nil,
                rms: nil,
                gap: nil,
                magType: "ml",
                type: "earthquake",
                title: place
            ),
            geometry: Geometry(type: "Point", coordinates: [-122.0, 37.5, 10.0])
        )
    }

    private func makeCollection(features: [Feature]) -> FeatureCollection {
        FeatureCollection(
            type: "FeatureCollection",
            metadata: FeedMetadata(
                generated: 1_732_800_000_000,
                url: nil,
                title: "Test Feed",
                status: 200,
                api: "1.14.1",
                count: features.count
            ),
            features: features,
            bbox: nil
        )
    }

    func testLoadSortsQuakesByMostRecent() async {
        let older = sampleFeature(id: "old", mag: 3.2, timeMs: 1_732_790_000_000, place: "Older Place")
        let newer = sampleFeature(id: "new", mag: 5.1, timeMs: 1_732_799_000_000, place: "Newer Place")
        let client = MockUSGSClient(summaryResult: .success(makeCollection(features: [older, newer])))
        let viewModel = FeedViewModel(client: client, defaultPeriod: .day, defaultLevel: .m2_5)

        await viewModel.loadIfNeeded()

        XCTAssertEqual(viewModel.state, .loaded)
        XCTAssertEqual(viewModel.quakes.map(\.id), ["new", "old"])
        XCTAssertFalse(viewModel.isEmpty)
        XCTAssertNil(viewModel.offlineBannerMessage)
    }

    func testLoadEmptyFeedSetsEmptyState() async {
        let client = MockUSGSClient(summaryResult: .success(makeCollection(features: [])))
        let viewModel = FeedViewModel(client: client)

        await viewModel.load()

        XCTAssertEqual(viewModel.state, .loaded)
        XCTAssertTrue(viewModel.isEmpty)
    }

    func testLoadFailureWithoutCacheSetsErrorState() async {
        let client = MockUSGSClient(summaryResult: .failure(APIError.networkUnavailable))
        let viewModel = FeedViewModel(client: client)

        await viewModel.load()

        XCTAssertEqual(viewModel.state, .error(.networkUnavailable))
        XCTAssertEqual(viewModel.errorValue, .networkUnavailable)
        XCTAssertTrue(viewModel.quakes.isEmpty)
    }

    func testLoadFailureWithCacheShowsCachedQuakesAndOfflineBanner() async {
        let cachedFeature = sampleFeature(id: "cached-1", mag: 4.7, timeMs: 1_732_795_000_000, place: "Cached Place")
        let client = MockUSGSClient(
            summaryResult: .failure(APIError.networkUnavailable),
            cachedResult: makeCollection(features: [cachedFeature])
        )
        let viewModel = FeedViewModel(client: client)

        await viewModel.load()

        XCTAssertEqual(viewModel.state, .loaded)
        XCTAssertEqual(viewModel.quakes.map(\.id), ["cached-1"])
        XCTAssertNotNil(viewModel.offlineBannerMessage)
    }

    func testFilterSelectionUpdatesRequestedParameters() async {
        let client = MockUSGSClient(summaryResult: .success(makeCollection(features: [])))
        let viewModel = FeedViewModel(client: client, defaultPeriod: .day, defaultLevel: .m2_5)

        viewModel.selectedPeriod = .week
        viewModel.selectedLevel = .m4_5
        await viewModel.load()

        let requestedPeriod = await client.lastRequestedPeriod
        let requestedLevel = await client.lastRequestedLevel
        XCTAssertEqual(requestedPeriod, .week)
        XCTAssertEqual(requestedLevel, .m4_5)
    }

    func testQuakeFormattersOutput() {
        let now = Date(timeIntervalSince1970: 1_732_800_000)
        XCTAssertEqual(QuakeFormatters.relativeTime(from: now.addingTimeInterval(-20), relativeTo: now), "Just now")
        XCTAssertEqual(QuakeFormatters.relativeTime(from: nil, relativeTo: now), "Unknown time")

        XCTAssertEqual(QuakeFormatters.depth(16.4, unit: .kilometers), "16.4 km deep")
        XCTAssertEqual(QuakeFormatters.depth(16.4, unit: .miles), "10.2 mi deep")
        XCTAssertEqual(QuakeFormatters.depth(nil, unit: .kilometers), "Depth N/A")

        XCTAssertEqual(QuakeFormatters.distance(42.3, unit: .kilometers), "42 km away")
        XCTAssertEqual(QuakeFormatters.distance(4.2, unit: .kilometers), "4.2 km away")
        XCTAssertNil(QuakeFormatters.distance(nil))

        XCTAssertEqual(
            QuakeFormatters.coordinates(latitude: 40.4218, longitude: -124.7125),
            "40.4218° N, 124.7125° W"
        )
    }
}
