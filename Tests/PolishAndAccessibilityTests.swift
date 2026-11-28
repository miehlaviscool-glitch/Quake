import MapKit
import SwiftUI
import XCTest
@testable import Quake

@MainActor
final class PolishAndAccessibilityTests: XCTestCase {
    private func sampleQuake(id: String, mag: Double, lat: Double, lon: Double) -> Feature {
        Feature(
            id: id,
            type: "Feature",
            properties: Properties(
                mag: mag,
                place: "Test \(id)",
                time: 1_732_800_000_000,
                updated: 1_732_800_000_000,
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
            geometry: Geometry(type: "Point", coordinates: [lon, lat, 10.0])
        )
    }

    func testAccessibleTextColorAdjustsLightModeYellow() {
        let lightYellow = MagnitudeSeverity.light.accessibleTextColor(for: .light)
        let darkYellow = MagnitudeSeverity.light.accessibleTextColor(for: .dark)
        XCTAssertNotEqual(lightYellow, darkYellow)
        XCTAssertEqual(MagnitudeSeverity.strong.accessibleTextColor(for: .light), .red)
    }

    func testMapViewModelMemoizesClusterResultsForIdenticalInputs() {
        let vm = QuakeMapViewModel(plateSegments: [])
        let quakes = [
            sampleQuake(id: "1", mag: 4.1, lat: 37.7, lon: -122.4),
            sampleQuake(id: "2", mag: 5.2, lat: 37.8, lon: -122.3)
        ]

        let first = vm.clusteredItems(from: quakes)
        let second = vm.clusteredItems(from: quakes)
        XCTAssertEqual(first, second)

        vm.updateVisibleRegion(
            MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: 37.75, longitude: -122.35),
                span: MKCoordinateSpan(latitudeDelta: 1.0, longitudeDelta: 1.0)
            )
        )
        let zoomed = vm.clusteredItems(from: quakes)
        XCTAssertEqual(zoomed.count, 2)
    }

    func testCachedFormattersRemainConsistent() {
        let date = Date(timeIntervalSince1970: 1_732_799_280)
        let utc1 = QuakeFormatters.utcTimestamp(from: date)
        let utc2 = QuakeFormatters.utcTimestamp(from: date)
        XCTAssertEqual(utc1, "2024-11-28 13:08:00 UTC")
        XCTAssertEqual(utc1, utc2)

        let rel = QuakeFormatters.relativeTime(from: date.addingTimeInterval(-300), relativeTo: date)
        XCTAssertFalse(rel.isEmpty)
    }

    func testWidgetBundleIDSuffixNormalization() {
        let fromWidget = AppIdentifiers(baseBundleID: "com.example.quake")
        XCTAssertEqual(fromWidget.widgetBundleID, "com.example.quake.widget")
        XCTAssertEqual(fromWidget.appGroupID, "group.com.example.quake")
        XCTAssertEqual(fromWidget.backgroundRefreshTaskID, "com.example.quake.refresh")
    }
}
