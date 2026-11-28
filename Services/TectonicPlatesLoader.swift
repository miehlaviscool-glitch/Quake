import CoreLocation
import Foundation

/// A single continuous polyline segment of a tectonic plate boundary, already split across the antimeridian.
struct TectonicBoundarySegment: Identifiable, Sendable {
    let id: String
    let name: String
    let coordinates: [CLLocationCoordinate2D]
}

private struct PlateFeatureCollection: Decodable {
    let features: [PlateFeature]
}

private struct PlateFeature: Decodable {
    let properties: PlateProperties?
    let geometry: PlateGeometry
}

private struct PlateProperties: Decodable {
    let name: String?
}

private struct PlateGeometry: Decodable {
    let type: String
    let lineCoordinates: [[Double]]?
    let multiLineCoordinates: [[[Double]]]?

    enum CodingKeys: String, CodingKey {
        case type
        case coordinates
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        type = try container.decode(String.self, forKey: .type)
        if type == "LineString" {
            lineCoordinates = try container.decode([[Double]].self, forKey: .coordinates)
            multiLineCoordinates = nil
        } else if type == "MultiLineString" {
            lineCoordinates = nil
            multiLineCoordinates = try container.decode([[[Double]]].self, forKey: .coordinates)
        } else {
            lineCoordinates = nil
            multiLineCoordinates = nil
        }
    }
}

/// Loads and parses bundled tectonic plate boundary GeoJSON into MapKit-ready polylines.
enum TectonicPlatesLoader {
    static func loadBundledSegments(bundle: Bundle = .main) -> [TectonicBoundarySegment] {
        guard let url = bundle.url(forResource: "tectonic_plates", withExtension: "geojson"),
              let data = try? Data(contentsOf: url) else {
            return []
        }
        return parse(data: data)
    }

    static func parse(data: Data) -> [TectonicBoundarySegment] {
        guard let collection = try? JSONDecoder().decode(PlateFeatureCollection.self, from: data) else {
            return []
        }

        var result: [TectonicBoundarySegment] = []
        for (featureIndex, feature) in collection.features.enumerated() {
            let name = feature.properties?.name ?? "Plate Boundary"
            let lines: [[[Double]]]
            if let single = feature.geometry.lineCoordinates {
                lines = [single]
            } else if let multi = feature.geometry.multiLineCoordinates {
                lines = multi
            } else {
                continue
            }

            for (lineIndex, rawLine) in lines.enumerated() {
                let coords: [CLLocationCoordinate2D] = rawLine.compactMap { pair in
                    guard pair.count >= 2 else { return nil }
                    return CLLocationCoordinate2D(latitude: pair[1], longitude: pair[0])
                }
                let splitRuns = splitAcrossAntimeridian(coords)
                for (runIndex, run) in splitRuns.enumerated() where run.count >= 2 {
                    result.append(
                        TectonicBoundarySegment(
                            id: "\(featureIndex)-\(lineIndex)-\(runIndex)",
                            name: name,
                            coordinates: run
                        )
                    )
                }
            }
        }
        return result
    }

    /// Splits a polyline whenever consecutive points cross the ±180° antimeridian so MapKit
    /// does not draw stray horizontal lines spanning the entire map.
    static func splitAcrossAntimeridian(_ coordinates: [CLLocationCoordinate2D]) -> [[CLLocationCoordinate2D]] {
        guard !coordinates.isEmpty else { return [] }
        var segments: [[CLLocationCoordinate2D]] = []
        var current: [CLLocationCoordinate2D] = [coordinates[0]]

        for index in 1..<coordinates.count {
            let prev = coordinates[index - 1]
            let next = coordinates[index]
            if abs(next.longitude - prev.longitude) > 180.0 {
                if current.count >= 2 {
                    segments.append(current)
                }
                current = [next]
            } else {
                current.append(next)
            }
        }

        if current.count >= 2 {
            segments.append(current)
        }
        return segments
    }
}
