import SwiftData
import XCTest
@testable import Quake

@MainActor
final class PersistenceAndSettingsTests: XCTestCase {
    private func sampleFeature(id: String, mag: Double, lat: Double, lon: Double, timeMs: Int64) -> Feature {
        Feature(
            id: id,
            type: "Feature",
            properties: Properties(
                mag: mag,
                place: "Place \(id)",
                time: timeMs,
                updated: timeMs,
                tz: nil,
                url: "https://earthquake.usgs.gov/earthquakes/eventpage/\(id)",
                detail: nil,
                felt: 12,
                cdi: 3.4,
                mmi: 3.8,
                alert: .green,
                status: "reviewed",
                tsunami: 0,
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
            geometry: Geometry(type: "Point", coordinates: [lon, lat, 14.5])
        )
    }

    func testSwiftDataSavedLocationAndCachedQuakeRoundTrip() throws {
        let container = QuakeModelContainer.makeContainer(inMemory: true)
        let context = container.mainContext

        let home = SavedLocation(
            name: "Home",
            subtitle: "San Francisco, CA",
            latitude: 37.7749,
            longitude: -122.4194,
            radiusKm: 150,
            alertEnabled: true
        )
        context.insert(home)

        let feature = sampleFeature(id: "nc12345", mag: 4.8, lat: 37.8, lon: -122.3, timeMs: 1_732_800_000_000)
        QuakeModelContainer.cacheFeatures([feature], in: context)

        let savedLocations = try context.fetch(FetchDescriptor<SavedLocation>())
        XCTAssertEqual(savedLocations.count, 1)
        XCTAssertEqual(savedLocations[0].name, "Home")
        XCTAssertEqual(savedLocations[0].radiusKm, 150)

        let cachedRecords = try context.fetch(FetchDescriptor<CachedQuakeRecord>())
        XCTAssertEqual(cachedRecords.count, 1)
        let restored = cachedRecords[0].toFeature()
        XCTAssertEqual(restored.id, "nc12345")
        XCTAssertEqual(restored.magnitude, 4.8)
        XCTAssertEqual(restored.depthKm, 14.5)
        XCTAssertEqual(restored.properties.alert, .green)

        QuakeModelContainer.clearCachedQuakes(in: context)
        let afterClear = try context.fetch(FetchDescriptor<CachedQuakeRecord>())
        XCTAssertTrue(afterClear.isEmpty)
        // Saved locations remain intact after clearing cache
        let locationsAfterClear = try context.fetch(FetchDescriptor<SavedLocation>())
        XCTAssertEqual(locationsAfterClear.count, 1)
    }

    func testSavedLocationActivityMatcherFiltersByRadius() {
        let home = SavedLocationSnapshot(
            name: "Home",
            latitude: 37.7749,
            longitude: -122.4194,
            radiusKm: 100
        )

        let nearby = sampleFeature(id: "near", mag: 3.5, lat: 37.90, lon: -122.30, timeMs: 1_732_800_000_000)
        let distant = sampleFeature(id: "far", mag: 6.2, lat: 35.68, lon: 139.69, timeMs: 1_732_800_100_000)

        let matches = SavedLocationActivityMatcher.nearbyQuakes(for: home, in: [nearby, distant])
        XCTAssertEqual(matches.count, 1)
        XCTAssertEqual(matches[0].quake.id, "near")
        XCTAssertLessThan(matches[0].distanceKm, 100)
    }

    func testAppSettingsPersistsAcrossInstances() {
        let suiteName = "quake.tests.settings.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let settings = AppSettings(defaults: defaults)
        settings.distanceUnit = .miles
        settings.defaultMagnitudeLevel = .m4_5
        settings.notificationMagnitudeThreshold = 5.5
        settings.notificationRadiusKm = 400
        settings.theme = .dark

        let reloaded = AppSettings(defaults: defaults)
        XCTAssertEqual(reloaded.distanceUnit, .miles)
        XCTAssertEqual(reloaded.defaultMagnitudeLevel, .m4_5)
        XCTAssertEqual(reloaded.notificationMagnitudeThreshold, 5.5)
        XCTAssertEqual(reloaded.notificationRadiusKm, 400)
        XCTAssertEqual(reloaded.theme, .dark)
        XCTAssertEqual(reloaded.theme.colorScheme, .dark)
        XCTAssertNil(AppTheme.system.colorScheme)
    }
}
