import CoreLocation
import MapKit
import XCTest
@testable import Quake

final class QuakeMapTests: XCTestCase {
    private func makeQuake(id: String, mag: Double, lat: Double, lon: Double) -> Feature {
        Feature(
            id: id,
            type: "Feature",
            properties: Properties(
                mag: mag,
                place: "Test Place \(id)",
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

    func testClustererGroupsNearbyQuakesWhenZoomedOutAndSplitsWhenZoomedIn() {
        let q1 = makeQuake(id: "q1", mag: 3.1, lat: 37.77, lon: -122.42)
        let q2 = makeQuake(id: "q2", mag: 6.2, lat: 37.90, lon: -122.30)
        let q3 = makeQuake(id: "q3", mag: 4.0, lat: 35.68, lon: 139.69) // Tokyo

        // Zoomed out globally: q1 & q2 collapse into a cluster, q3 stays single
        let zoomedOutSpan = MKCoordinateSpan(latitudeDelta: 80, longitudeDelta: 120)
        let clustered = QuakeMapClusterer.cluster(features: [q1, q2, q3], visibleSpan: zoomedOutSpan)

        XCTAssertEqual(clustered.count, 2)
        let clusters = clustered.compactMap { item -> QuakeCluster? in
            if case .cluster(let c) = item { return c }
            return nil
        }
        XCTAssertEqual(clusters.count, 1)
        XCTAssertEqual(clusters[0].count, 2)
        XCTAssertEqual(clusters[0].maxMagnitude, 6.2)
        XCTAssertEqual(clusters[0].maxSeverity, .strong)

        // Zoomed in closely: all 3 stay individual singles
        let zoomedInSpan = MKCoordinateSpan(latitudeDelta: 1.5, longitudeDelta: 1.5)
        let singles = QuakeMapClusterer.cluster(features: [q1, q2, q3], visibleSpan: zoomedInSpan)
        XCTAssertEqual(singles.count, 3)
        XCTAssertTrue(singles.allSatisfy { item in
            if case .single = item { return true }
            return false
        })
    }

    func testMarkerDiameterScalesWithMagnitude() {
        let small = QuakeMapClusterer.markerDiameter(for: 1.5)
        let medium = QuakeMapClusterer.markerDiameter(for: 4.5)
        let large = QuakeMapClusterer.markerDiameter(for: 7.5)

        XCTAssertLessThan(small, medium)
        XCTAssertLessThan(medium, large)
    }

    func testBundledTectonicPlatesGeoJSONLoadsAndSplitsAntimeridian() {
        let segments = TectonicPlatesLoader.loadBundledSegments(bundle: .main)
        XCTAssertGreaterThanOrEqual(segments.count, 10)

        // Verify no segment has an unsplit antimeridian jump > 180 degrees
        for segment in segments {
            XCTAssertGreaterThanOrEqual(segment.coordinates.count, 2)
            for idx in 1..<segment.coordinates.count {
                let deltaLon = abs(segment.coordinates[idx].longitude - segment.coordinates[idx - 1].longitude)
                XCTAssertLessThanOrEqual(deltaLon, 180.0, "Unsplit antimeridian segment in \(segment.name)")
            }
        }
    }
}
