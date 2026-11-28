import XCTest
@testable import Quake

private actor MockDetailClient: USGSClientProtocol {
    let detailResult: Result<EventDetail, Error>
    private(set) var detailFetchCount = 0

    init(detailResult: Result<EventDetail, Error>) {
        self.detailResult = detailResult
    }

    func fetchSummary(level: FeedMagnitudeLevel, period: FeedPeriod, forceRefresh: Bool) async throws -> FeatureCollection {
        throw APIError.invalidURL
    }

    func cachedSummary(level: FeedMagnitudeLevel, period: FeedPeriod) async -> FeatureCollection? {
        nil
    }

    func queryEvents(_ query: FDSNQuery, forceRefresh: Bool) async throws -> FeatureCollection {
        throw APIError.invalidURL
    }

    func queryCount(_ query: FDSNQuery) async throws -> FDSNCountResponse {
        FDSNCountResponse(count: 0, maxAllowed: nil)
    }

    func fetchEventDetail(url: URL, forceRefresh: Bool) async throws -> EventDetail {
        detailFetchCount += 1
        return try detailResult.get()
    }

    func clearCache() async {}
    func cacheSizeBytes() async -> Int64 { 0 }
}

@MainActor
final class QuakeDetailViewModelTests: XCTestCase {
    private func sampleQuake(detailURL: String? = "https://earthquake.usgs.gov/earthquakes/feed/v1.0/detail/nc75000001.geojson") -> Feature {
        Feature(
            id: "nc75000001",
            type: "Feature",
            properties: Properties(
                mag: 6.4,
                place: "42 km WSW of Ferndale, CA",
                time: 1_732_799_280_000,
                updated: 1_732_799_900_000,
                tz: -480,
                url: "https://earthquake.usgs.gov/earthquakes/eventpage/nc75000001",
                detail: detailURL,
                felt: 1200,
                cdi: 6.5,
                mmi: 7.0,
                alert: .orange,
                status: "reviewed",
                tsunami: 1,
                sig: 1120,
                net: "nc",
                code: "75000001",
                ids: nil,
                sources: nil,
                types: ",origin,",
                nst: 86,
                dmin: 0.12,
                rms: 0.19,
                gap: 124.5,
                magType: "mww",
                type: "earthquake",
                title: "M 6.4 - 42 km WSW of Ferndale, CA"
            ),
            geometry: Geometry(type: "Point", coordinates: [-124.7125, 40.4218, 16.4])
        )
    }

    private func loadDetailFixture() throws -> EventDetail {
        let bundle = Bundle(for: Self.self)
        guard let url = bundle.url(forResource: "event_detail_sample", withExtension: "geojson") else {
            throw APIError.invalidURL
        }
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(EventDetail.self, from: data)
    }

    func testLoadDetailEnrichesEventProducts() async throws {
        let detailFixture = try loadDetailFixture()
        let client = MockDetailClient(detailResult: .success(detailFixture))
        let viewModel = QuakeDetailViewModel(quake: sampleQuake(), client: client)

        await viewModel.loadDetail()

        XCTAssertFalse(viewModel.isLoadingDetail)
        XCTAssertNil(viewModel.detailError)
        XCTAssertTrue(viewModel.hasShakeMap)
        XCTAssertTrue(viewModel.hasDYFI)
        XCTAssertEqual(viewModel.effectiveFeltCount, 1428)
        XCTAssertEqual(viewModel.effectiveMMI, 7.1)
        XCTAssertEqual(viewModel.effectiveCDI, 6.8)
        XCTAssertEqual(viewModel.effectivePagerAlert, .orange)
        XCTAssertEqual(viewModel.effectiveMagType, "MWW")
        XCTAssertTrue(viewModel.isTsunamiWarning)
    }

    func testLoadDetailSkipsNetworkWhenDetailURLMissing() async {
        let client = MockDetailClient(detailResult: .failure(APIError.networkUnavailable))
        let viewModel = QuakeDetailViewModel(quake: sampleQuake(detailURL: nil), client: client)

        await viewModel.loadDetail()

        let fetchCount = await client.detailFetchCount
        XCTAssertEqual(fetchCount, 0)
        XCTAssertNil(viewModel.detailError)
        XCTAssertEqual(viewModel.effectiveFeltCount, 1200)
    }

    func testLoadDetailFailurePreservesBaseSummaryAndSetsDetailError() async {
        let client = MockDetailClient(detailResult: .failure(APIError.networkUnavailable))
        let viewModel = QuakeDetailViewModel(quake: sampleQuake(), client: client)

        await viewModel.loadDetail()

        XCTAssertEqual(viewModel.detailError, .networkUnavailable)
        XCTAssertEqual(viewModel.effectiveMagnitude, 6.4)
        XCTAssertEqual(viewModel.effectivePagerAlert, .orange)
        XCTAssertTrue(viewModel.isTsunamiWarning)
    }

    func testUTCIntensityAndShareFormatters() {
        let date = Date(timeIntervalSince1970: 1_732_799_280)
        XCTAssertEqual(QuakeFormatters.utcTimestamp(from: date), "2024-11-28 13:08:00 UTC")
        XCTAssertEqual(QuakeFormatters.intensityDescription(7.1), "VII (7.1) · Very Strong")
        XCTAssertEqual(QuakeFormatters.intensityDescription(4.0), "IV (4.0) · Light")
        XCTAssertNil(QuakeFormatters.intensityDescription(nil))

        let share = QuakeFormatters.shareText(for: sampleQuake(), unit: .kilometers)
        XCTAssertTrue(share.contains("M 6.4 Earthquake"))
        XCTAssertTrue(share.contains("Tsunami advisory issued"))
        XCTAssertTrue(share.contains("https://earthquake.usgs.gov/earthquakes/eventpage/nc75000001"))
    }
}
