import CoreLocation
import XCTest
@testable import Quake

private actor MockSearchClient: USGSClientProtocol {
    var countValue: Int
    var features: [Feature]
    private(set) var queryCountCalls = 0
    private(set) var queryEventsCalls = 0
    private(set) var lastQuery: FDSNQuery?

    init(countValue: Int, features: [Feature]) {
        self.countValue = countValue
        self.features = features
    }

    func fetchSummary(level: FeedMagnitudeLevel, period: FeedPeriod, forceRefresh: Bool) async throws -> FeatureCollection {
        throw APIError.invalidURL
    }

    func cachedSummary(level: FeedMagnitudeLevel, period: FeedPeriod) async -> FeatureCollection? { nil }

    func queryEvents(_ query: FDSNQuery, forceRefresh: Bool) async throws -> FeatureCollection {
        queryEventsCalls += 1
        lastQuery = query
        return FeatureCollection(
            type: "FeatureCollection",
            metadata: FeedMetadata(generated: 1_732_800_000_000, url: nil, title: nil, status: 200, api: nil, count: features.count),
            features: features,
            bbox: nil
        )
    }

    func queryCount(_ query: FDSNQuery) async throws -> FDSNCountResponse {
        queryCountCalls += 1
        lastQuery = query
        return FDSNCountResponse(count: countValue, maxAllowed: 20000)
    }

    func fetchEventDetail(url: URL, forceRefresh: Bool) async throws -> EventDetail {
        throw APIError.invalidURL
    }

    func clearCache() async {}
    func cacheSizeBytes() async -> Int64 { 0 }
}

@MainActor
final class SearchAndLocationTests: XCTestCase {
    private func makeQuake(id: String, mag: Double, lat: Double, lon: Double, timeMs: Int64) -> Feature {
        Feature(
            id: id,
            type: "Feature",
            properties: Properties(
                mag: mag,
                place: "Place \(id)",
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
                title: nil
            ),
            geometry: Geometry(type: "Point", coordinates: [lon, lat, 12.0])
        )
    }

    func testGeoDistanceBetweenSanFranciscoAndLosAngeles() {
        let km = GeoDistance.kilometers(
            fromLat: 37.7749,
            fromLon: -122.4194,
            toLat: 34.0522,
            toLon: -118.2437
        )
        XCTAssertEqual(km, 559.0, accuracy: 8.0)

        let zero = GeoDistance.kilometers(
            fromLat: 37.7749,
            fromLon: -122.4194,
            toLat: 37.7749,
            toLon: -122.4194
        )
        XCTAssertEqual(zero, 0.0, accuracy: 0.001)
    }

    func testSearchChecksCountBeforeLargeQueryAndRequiresConfirmation() async {
        let sample = makeQuake(id: "q1", mag: 5.0, lat: 37.7, lon: -122.4, timeMs: 1_732_800_000_000)
        let client = MockSearchClient(countValue: 1200, features: [sample])
        let viewModel = SearchViewModel(client: client)

        // First search stops at confirmation because count > 500
        await viewModel.search(userCoordinate: nil, confirmLargeQuery: false)

        let countCalls = await client.queryCountCalls
        let eventCalls = await client.queryEventsCalls
        XCTAssertEqual(countCalls, 1)
        XCTAssertEqual(eventCalls, 0)
        XCTAssertTrue(viewModel.requiresLargeQueryConfirmation)
        XCTAssertEqual(viewModel.totalMatchingCount, 1200)

        // Confirmed search fetches events
        await viewModel.search(userCoordinate: nil, confirmLargeQuery: true)
        let eventCallsAfterConfirm = await client.queryEventsCalls
        XCTAssertEqual(eventCallsAfterConfirm, 1)
        XCTAssertFalse(viewModel.requiresLargeQueryConfirmation)
        XCTAssertEqual(viewModel.results.count, 1)
    }

    func testSearchZeroCountSkipsEventsQuery() async {
        let client = MockSearchClient(countValue: 0, features: [])
        let viewModel = SearchViewModel(client: client)

        await viewModel.search(userCoordinate: nil)

        let eventCalls = await client.queryEventsCalls
        XCTAssertEqual(eventCalls, 0)
        XCTAssertTrue(viewModel.hasSearched)
        XCTAssertTrue(viewModel.results.isEmpty)
    }

    func testSearchSortsByClosestDistanceToUser() async {
        let userCoord = CLLocationCoordinate2D(latitude: 37.7749, longitude: -122.4194)
        let far = makeQuake(id: "far", mag: 5.5, lat: 35.68, lon: 139.69, timeMs: 1_732_800_000_000)
        let near = makeQuake(id: "near", mag: 3.0, lat: 37.90, lon: -122.30, timeMs: 1_732_790_000_000)

        let client = MockSearchClient(countValue: 2, features: [far, near])
        let viewModel = SearchViewModel(client: client)
        viewModel.sortOption = .closest
        viewModel.useDepthFilter = true
        viewModel.minDepthKm = 5
        viewModel.maxDepthKm = 150

        await viewModel.search(userCoordinate: userCoord)

        XCTAssertEqual(viewModel.results.map(\.id), ["near", "far"])
        let sentQuery = await client.lastQuery
        XCTAssertEqual(sentQuery?.minDepthKm, 5)
        XCTAssertEqual(sentQuery?.maxDepthKm, 150)
    }
}
