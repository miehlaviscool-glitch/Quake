import UserNotifications
import XCTest
@testable import Quake

private actor MockNotificationDeliverer: LocalNotificationDelivering {
    var status: UNAuthorizationStatus = .authorized
    private(set) var delivered: [LocalNotificationPayload] = []

    func authorizationStatus() async -> UNAuthorizationStatus { status }
    func requestAuthorization() async throws -> Bool { true }
    func deliver(_ payload: LocalNotificationPayload) async throws {
        delivered.append(payload)
    }
}

private actor MockAlertFeedClient: USGSClientProtocol {
    let features: [Feature]

    init(features: [Feature]) {
        self.features = features
    }

    func fetchSummary(level: FeedMagnitudeLevel, period: FeedPeriod, forceRefresh: Bool) async throws -> FeatureCollection {
        FeatureCollection(
            type: "FeatureCollection",
            metadata: FeedMetadata(generated: 1_732_800_000_000, url: nil, title: nil, status: 200, api: nil, count: features.count),
            features: features,
            bbox: nil
        )
    }

    func cachedSummary(level: FeedMagnitudeLevel, period: FeedPeriod) async -> FeatureCollection? { nil }
    func queryEvents(_ query: FDSNQuery, forceRefresh: Bool) async throws -> FeatureCollection { throw APIError.invalidURL }
    func queryCount(_ query: FDSNQuery) async throws -> FDSNCountResponse { FDSNCountResponse(count: 0, maxAllowed: nil) }
    func fetchEventDetail(url: URL, forceRefresh: Bool) async throws -> EventDetail { throw APIError.invalidURL }
    func clearCache() async {}
    func cacheSizeBytes() async -> Int64 { 0 }
}

@MainActor
final class NotificationServiceTests: XCTestCase {
    private func makeQuake(
        id: String,
        mag: Double,
        lat: Double,
        lon: Double,
        date: Date,
        tsunami: Int = 0
    ) -> Feature {
        let ms = Int64(date.timeIntervalSince1970 * 1000.0)
        return Feature(
            id: id,
            type: "Feature",
            properties: Properties(
                mag: mag,
                place: "Near \(id)",
                time: ms,
                updated: ms,
                tz: nil,
                url: nil,
                detail: nil,
                felt: nil,
                cdi: nil,
                mmi: nil,
                alert: nil,
                status: "reviewed",
                tsunami: tsunami,
                sig: 200,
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

    func testAlertEvaluatorFiltersByMagnitudeRadiusRecencyAndDuplicates() {
        let now = Date(timeIntervalSince1970: 1_732_800_000)
        let home = SavedLocationSnapshot(name: "Home", latitude: 37.7749, longitude: -122.4194, radiusKm: 150, alertEnabled: true)
        let work = SavedLocationSnapshot(name: "Work", latitude: 37.80, longitude: -122.27, radiusKm: 150, alertEnabled: true)
        let muted = SavedLocationSnapshot(name: "Tokyo", latitude: 35.68, longitude: 139.69, radiusKm: 300, alertEnabled: false)

        let matching = makeQuake(id: "match-1", mag: 5.2, lat: 37.81, lon: -122.26, date: now.addingTimeInterval(-600))
        let tooSmall = makeQuake(id: "small-1", mag: 2.8, lat: 37.80, lon: -122.40, date: now.addingTimeInterval(-600))
        let alreadySent = makeQuake(id: "dup-1", mag: 5.5, lat: 37.80, lon: -122.40, date: now.addingTimeInterval(-600))
        let stale = makeQuake(id: "old-1", mag: 6.0, lat: 37.80, lon: -122.40, date: now.addingTimeInterval(-48 * 3600))
        let mutedArea = makeQuake(id: "tokyo-1", mag: 6.5, lat: 35.69, lon: 139.70, date: now.addingTimeInterval(-600))

        let results = QuakeAlertEvaluator.evaluate(
            features: [matching, tooSmall, alreadySent, stale, mutedArea],
            savedLocations: [home, work, muted],
            minMagnitude: 4.0,
            defaultRadiusKm: 250,
            alreadyNotifiedIDs: ["dup-1"],
            now: now
        )

        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(results[0].quake.id, "match-1")
        // Closest saved location (Work) is selected
        XCTAssertEqual(results[0].matchedLocation.name, "Work")
    }

    func testNotificationServiceDeduplicatesAcrossRepeatedChecks() async {
        let suiteName = "quake.tests.notifications.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let now = Date(timeIntervalSince1970: 1_732_800_000)
        let home = SavedLocationSnapshot(name: "Home", latitude: 37.7749, longitude: -122.4194, radiusKm: 200, alertEnabled: true)
        let quake = makeQuake(id: "nc99999", mag: 5.6, lat: 37.90, lon: -122.30, date: now.addingTimeInterval(-300), tsunami: 1)

        let deliverer = MockNotificationDeliverer()
        let store = NotifiedEventStore(defaults: defaults)
        let service = NotificationService(deliverer: deliverer, eventStore: store)
        let client = MockAlertFeedClient(features: [quake])

        // First check posts 1 notification
        let firstCount = await service.checkAndDeliverAlerts(
            client: client,
            savedLocations: [home],
            minMagnitude: 4.0,
            defaultRadiusKm: 250,
            unit: .kilometers,
            now: now
        )
        XCTAssertEqual(firstCount, 1)
        let deliveredAfterFirst = await deliverer.delivered
        XCTAssertEqual(deliveredAfterFirst.count, 1)
        XCTAssertEqual(deliveredAfterFirst[0].identifier, "quake-nc99999")
        XCTAssertTrue(deliveredAfterFirst[0].body.contains("Tsunami advisory flagged"))
        XCTAssertTrue(store.contains("nc99999"))

        // Second check with same feed delivers 0 notifications (deduplicated by event ID)
        let secondCount = await service.checkAndDeliverAlerts(
            client: client,
            savedLocations: [home],
            minMagnitude: 4.0,
            defaultRadiusKm: 250,
            unit: .kilometers,
            now: now.addingTimeInterval(600)
        )
        XCTAssertEqual(secondCount, 0)
        let deliveredAfterSecond = await deliverer.delivered
        XCTAssertEqual(deliveredAfterSecond.count, 1)
    }
}
