import Foundation
import MapKit
import Observation
import SwiftUI

enum QuakeMapStyleOption: String, CaseIterable, Identifiable, Sendable {
    case standard
    case hybrid
    case imagery

    var id: String { rawValue }

    var label: String {
        switch self {
        case .standard: return "Standard"
        case .hybrid: return "Hybrid"
        case .imagery: return "Satellite"
        }
    }

    var mapStyle: MapStyle {
        switch self {
        case .standard: return .standard(elevation: .flat)
        case .hybrid: return .hybrid(elevation: .flat)
        case .imagery: return .imagery(elevation: .flat)
        }
    }
}

@MainActor
@Observable
final class QuakeMapViewModel {
    var cameraPosition: MapCameraPosition
    var visibleRegion: MKCoordinateRegion
    var showTectonicPlates = true
    var showLegend = false
    var mapStyleOption: QuakeMapStyleOption = .standard
    var selectedQuake: Feature?
    var plateSegments: [TectonicBoundarySegment]

    private struct ClusterCacheKey: Equatable {
        let featureIDs: [String]
        let latDeltaBucket: Int
        let lonDeltaBucket: Int
    }

    private var lastClusterKey: ClusterCacheKey?
    private var cachedClusterItems: [QuakeMapItem] = []

    init(
        initialRegion: MKCoordinateRegion = MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 20.0, longitude: -115.0),
            span: MKCoordinateSpan(latitudeDelta: 75.0, longitudeDelta: 95.0)
        ),
        plateSegments: [TectonicBoundarySegment]? = nil
    ) {
        self.visibleRegion = initialRegion
        self.cameraPosition = .region(initialRegion)
        self.plateSegments = plateSegments ?? TectonicPlatesLoader.loadBundledSegments()
    }

    func clusteredItems(from features: [Feature]) -> [QuakeMapItem] {
        let key = ClusterCacheKey(
            featureIDs: features.map(\.id),
            latDeltaBucket: Int((visibleRegion.span.latitudeDelta * 10).rounded()),
            lonDeltaBucket: Int((visibleRegion.span.longitudeDelta * 10).rounded())
        )
        if key == lastClusterKey {
            return cachedClusterItems
        }
        let computed = QuakeMapClusterer.cluster(features: features, visibleSpan: visibleRegion.span)
        lastClusterKey = key
        cachedClusterItems = computed
        return computed
    }

    func updateVisibleRegion(_ region: MKCoordinateRegion) {
        visibleRegion = region
    }

    func focusOnCluster(_ cluster: QuakeCluster) {
        selectedQuake = nil
        let targetRegion = MKCoordinateRegion(
            center: cluster.coordinate,
            span: cluster.boundingSpan
        )
        visibleRegion = targetRegion
        cameraPosition = .region(targetRegion)
    }

    func selectQuake(_ feature: Feature) {
        selectedQuake = feature
    }

    func clearSelection() {
        selectedQuake = nil
    }

    func focusOnCoordinate(_ coordinate: CLLocationCoordinate2D, spanDelta: Double = 8.0) {
        let region = MKCoordinateRegion(
            center: coordinate,
            span: MKCoordinateSpan(latitudeDelta: spanDelta, longitudeDelta: spanDelta)
        )
        visibleRegion = region
        cameraPosition = .region(region)
    }
}
