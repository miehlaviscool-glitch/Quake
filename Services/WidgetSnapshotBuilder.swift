import CoreLocation
import Foundation
import WidgetKit

/// Builds `WidgetQuakeSnapshot` payloads from live USGS features and triggers WidgetKit timeline reloads.
enum WidgetSnapshotBuilder {
    static func buildSnapshot(
        from features: [Feature],
        referenceCoordinate: CLLocationCoordinate2D?,
        unit: DistanceUnit,
        now: Date = Date()
    ) -> WidgetQuakeSnapshot {
        let sortedByRecent = features.sorted { ($0.properties.time ?? 0) > ($1.properties.time ?? 0) }

        // Latest significant quake: prefer M4.5+ most recent, otherwise highest magnitude in feed.
        let significantFeature = sortedByRecent.first(where: { ($0.magnitude ?? 0) >= 4.5 })
            ?? sortedByRecent.max(by: { ($0.magnitude ?? -10) < ($1.magnitude ?? -10) })

        let latestSignificant = significantFeature.map { feature in
            makeItem(feature: feature, referenceCoordinate: referenceCoordinate)
        }

        // Latest 3 nearby quakes: sort by distance if a reference coordinate exists, else most recent.
        let nearbySource: [Feature]
        if let ref = referenceCoordinate {
            nearbySource = sortedByRecent.sorted { lhs, rhs in
                let d1 = GeoDistance.kilometers(from: ref, to: lhs) ?? .greatestFiniteMagnitude
                let d2 = GeoDistance.kilometers(from: ref, to: rhs) ?? .greatestFiniteMagnitude
                return d1 < d2
            }
        } else {
            nearbySource = sortedByRecent
        }

        let nearbyItems = nearbySource.prefix(3).map { feature in
            makeItem(feature: feature, referenceCoordinate: referenceCoordinate)
        }

        return WidgetQuakeSnapshot(
            updatedAt: now,
            unit: unit,
            latestSignificant: latestSignificant,
            nearbyQuakes: nearbyItems
        )
    }

    static func syncToWidget(
        features: [Feature],
        referenceCoordinate: CLLocationCoordinate2D?,
        unit: DistanceUnit,
        store: WidgetSnapshotStore = WidgetSnapshotStore()
    ) {
        let snapshot = buildSnapshot(
            from: features,
            referenceCoordinate: referenceCoordinate,
            unit: unit
        )
        store.save(snapshot)
        WidgetCenter.shared.reloadAllTimelines()
    }

    private static func makeItem(
        feature: Feature,
        referenceCoordinate: CLLocationCoordinate2D?
    ) -> WidgetQuakeItem {
        WidgetQuakeItem(
            id: feature.id,
            magnitude: feature.magnitude,
            place: feature.displayPlace,
            date: feature.date,
            depthKm: feature.depthKm,
            distanceKm: GeoDistance.kilometers(from: referenceCoordinate, to: feature),
            isTsunamiWarning: feature.isTsunamiWarning
        )
    }
}
