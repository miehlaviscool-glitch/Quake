import CoreLocation
import XCTest
@testable import Quake

final class WidgetSnapshotTests: XCTestCase {
    private func makeQuake(
        id: String,
        mag: Double,
        lat: Double,
        lon: Double,
        timeMs: Int64,
        tsunami: Int = 0
    ) -> Feature {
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
                tsunami: tsunami,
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
            geometry: Geometry(type: "Point", coordinates: [lon, lat, 15.0])
        )
    }

    func testWidgetSnapshotBuilderSelectsSignificantAndThreeNearest() {
        let userCoord = CLLocationCoordinate2D(latitude: 37.7749, longitude: -122.4194)
        let features = [
            makeQuake(id: "near-1", mag: 2.8, lat: 37.80, lon: -122.35, timeMs: 1_732_800_100_000),
            makeQuake(id: "near-2", mag: 3.4, lat: 37.90, lon: -122.20, timeMs: 1_732_800_200_000),
            makeQuake(id: "mid-3", mag: 4.9, lat: 36.50, lon: -121.00, timeMs: 1_732_800_300_000),
            makeQuake(id: "far-sig", mag: 6.5, lat: 35.68, lon: 139.69, timeMs: 1_732_800_400_000, tsunami: 1)
        ]

        let snapshot = WidgetSnapshotBuilder.buildSnapshot(
            from: features,
            referenceCoordinate: userCoord,
            unit: .miles
        )

        XCTAssertEqual(snapshot.unit, .miles)
        XCTAssertEqual(snapshot.latestSignificant?.id, "far-sig")
        XCTAssertEqual(snapshot.latestSignificant?.isTsunamiWarning, true)
        XCTAssertEqual(snapshot.nearbyQuakes.count, 3)
        XCTAssertEqual(snapshot.nearbyQuakes.map(\.id), ["near-1", "near-2", "mid-3"])
        XCTAssertNotNil(snapshot.nearbyQuakes[0].distanceKm)
    }

    func testWidgetSnapshotStoreRoundTripPersistence() {
        let suite = "quake.tests.widget.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = WidgetSnapshotStore(defaults: defaults)
        XCTAssertNil(store.load())

        let snapshot = WidgetQuakeSnapshot.placeholder
        store.save(snapshot)

        let loaded = store.load()
        XCTAssertNotNil(loaded)
        XCTAssertEqual(loaded?.latestSignificant?.id, snapshot.latestSignificant?.id)
        XCTAssertEqual(loaded?.nearbyQuakes.count, 3)

        store.clear()
        XCTAssertNil(store.load())
    }
}
