import Foundation

struct QuakeAlertCandidate: Equatable, Sendable {
    let quake: Feature
    let matchedLocation: SavedLocationSnapshot
    let distanceKm: Double
}

/// Pure alert matching engine: filters earthquakes by magnitude threshold, saved-location radius,
/// recency, and previously notified event IDs.
enum QuakeAlertEvaluator {
    static let defaultMaxEventAge: TimeInterval = 24 * 60 * 60

    static func evaluate(
        features: [Feature],
        savedLocations: [SavedLocationSnapshot],
        minMagnitude: Double,
        defaultRadiusKm: Double,
        alreadyNotifiedIDs: Set<String>,
        now: Date = Date(),
        maxEventAge: TimeInterval = defaultMaxEventAge
    ) -> [QuakeAlertCandidate] {
        let activeLocations = savedLocations.filter(\.alertEnabled)
        guard !activeLocations.isEmpty else { return [] }

        var candidates: [QuakeAlertCandidate] = []
        var seenInBatch: Set<String> = []

        for feature in features {
            guard !alreadyNotifiedIDs.contains(feature.id),
                  !seenInBatch.contains(feature.id),
                  let magnitude = feature.magnitude,
                  magnitude >= minMagnitude,
                  let lat = feature.latitude,
                  let lon = feature.longitude else {
                continue
            }

            if let eventDate = feature.date {
                let age = now.timeIntervalSince(eventDate)
                if age > maxEventAge || age < -300 {
                    continue
                }
            }

            var bestMatch: (location: SavedLocationSnapshot, distance: Double)?
            for location in activeLocations {
                let effectiveRadius = location.radiusKm > 0 ? location.radiusKm : defaultRadiusKm
                let distance = GeoDistance.kilometers(
                    fromLat: location.latitude,
                    fromLon: location.longitude,
                    toLat: lat,
                    toLon: lon
                )
                if distance <= effectiveRadius {
                    if let currentBest = bestMatch {
                        if distance < currentBest.distance {
                            bestMatch = (location, distance)
                        }
                    } else {
                        bestMatch = (location, distance)
                    }
                }
            }

            if let bestMatch {
                seenInBatch.insert(feature.id)
                candidates.append(
                    QuakeAlertCandidate(
                        quake: feature,
                        matchedLocation: bestMatch.location,
                        distanceKm: bestMatch.distance
                    )
                )
            }
        }

        return candidates.sorted { ($0.quake.magnitude ?? 0) > ($1.quake.magnitude ?? 0) }
    }
}
