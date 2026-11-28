import CoreLocation
import Foundation
import MapKit

/// Renderable annotation item for the seismic map: either a single earthquake or a zoom-level cluster.
enum QuakeMapItem: Identifiable, Hashable, Sendable {
    case single(Feature)
    case cluster(QuakeCluster)

    var id: String {
        switch self {
        case .single(let feature):
            return "quake-\(feature.id)"
        case .cluster(let cluster):
            return cluster.id
        }
    }

    var coordinate: CLLocationCoordinate2D {
        switch self {
        case .single(let feature):
            return CLLocationCoordinate2D(
                latitude: feature.latitude ?? 0,
                longitude: feature.longitude ?? 0
            )
        case .cluster(let cluster):
            return cluster.coordinate
        }
    }

    var severity: MagnitudeSeverity {
        switch self {
        case .single(let feature):
            return feature.severity
        case .cluster(let cluster):
            return cluster.maxSeverity
        }
    }
}

struct QuakeCluster: Identifiable, Hashable, Sendable {
    let id: String
    let latitude: Double
    let longitude: Double
    let features: [Feature]

    var count: Int { features.count }

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var maxMagnitude: Double? {
        features.compactMap(\.magnitude).max()
    }

    var maxSeverity: MagnitudeSeverity {
        MagnitudeSeverity(magnitude: maxMagnitude)
    }

    var boundingSpan: MKCoordinateSpan {
        let lats = features.compactMap(\.latitude)
        let lons = features.compactMap(\.longitude)
        guard let minLat = lats.min(), let maxLat = lats.max(),
              let minLon = lons.min(), let maxLon = lons.max() else {
            return MKCoordinateSpan(latitudeDelta: 2.0, longitudeDelta: 2.0)
        }
        let latDelta = max((maxLat - minLat) * 1.6, 0.8)
        let lonDelta = max((maxLon - minLon) * 1.6, 0.8)
        return MKCoordinateSpan(latitudeDelta: min(latDelta, 60), longitudeDelta: min(lonDelta, 60))
    }
}

/// Deterministic spatial grid clusterer that groups nearby earthquakes when zoomed out
/// and expands them into individual markers as the user zooms in.
enum QuakeMapClusterer {
    /// Minimum latitude span below which individual markers are always shown unclustered.
    static let unclusteredLatitudeSpanThreshold: Double = 3.0

    static func cluster(
        features: [Feature],
        visibleSpan: MKCoordinateSpan,
        gridDivisions: Double = 9.0
    ) -> [QuakeMapItem] {
        let mappable = features.filter { $0.latitude != nil && $0.longitude != nil }
        guard !mappable.isEmpty else { return [] }

        // When zoomed in closely, show every earthquake individually.
        if visibleSpan.latitudeDelta < unclusteredLatitudeSpanThreshold {
            return mappable.map { .single($0) }
        }

        let cellLat = max(visibleSpan.latitudeDelta / gridDivisions, 0.35)
        let cellLon = max(visibleSpan.longitudeDelta / gridDivisions, 0.35)

        struct GridKey: Hashable {
            let row: Int
            let col: Int
        }

        var buckets: [GridKey: [Feature]] = [:]
        for feature in mappable {
            guard let lat = feature.latitude, let lon = feature.longitude else { continue }
            let row = Int(floor((lat + 90.0) / cellLat))
            let col = Int(floor((lon + 180.0) / cellLon))
            buckets[GridKey(row: row, col: col), default: []].append(feature)
        }

        var items: [QuakeMapItem] = []
        items.reserveCapacity(buckets.count)

        for (key, group) in buckets {
            if group.count == 1, let only = group.first {
                items.append(.single(only))
            } else {
                let validCoords = group.compactMap { f -> (Double, Double)? in
                    guard let lat = f.latitude, let lon = f.longitude else { return nil }
                    return (lat, lon)
                }
                let avgLat = validCoords.map(\.0).reduce(0, +) / Double(max(validCoords.count, 1))
                let avgLon = validCoords.map(\.1).reduce(0, +) / Double(max(validCoords.count, 1))
                let sortedGroup = group.sorted { ($0.magnitude ?? -10) > ($1.magnitude ?? -10) }
                let clusterID = "cluster-\(key.row)-\(key.col)-\(group.count)"
                items.append(
                    .cluster(
                        QuakeCluster(
                            id: clusterID,
                            latitude: avgLat,
                            longitude: avgLon,
                            features: sortedGroup
                        )
                    )
                )
            }
        }

        // Draw smaller magnitude markers first so major quakes appear on top.
        return items.sorted { lhs, rhs in
            priorityScore(for: lhs) < priorityScore(for: rhs)
        }
    }

    static func markerDiameter(for magnitude: Double?) -> CGFloat {
        guard let magnitude else { return 18 }
        let clamped = max(1.0, min(8.5, magnitude))
        return CGFloat(14.0 + (clamped * 3.8))
    }

    private static func priorityScore(for item: QuakeMapItem) -> Double {
        switch item {
        case .single(let feature):
            return feature.magnitude ?? 0
        case .cluster(let cluster):
            return (cluster.maxMagnitude ?? 0) + 0.5
        }
    }
}
