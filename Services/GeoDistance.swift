import CoreLocation
import Foundation

/// Pure coordinate distance utility (Haversine via `CLLocation`) used across Feed, Map, Search, and Notifications.
enum GeoDistance {
    static func kilometers(
        fromLat lat1: Double,
        fromLon lon1: Double,
        toLat lat2: Double,
        toLon lon2: Double
    ) -> Double {
        let a = CLLocation(latitude: lat1, longitude: lon1)
        let b = CLLocation(latitude: lat2, longitude: lon2)
        return a.distance(from: b) / 1000.0
    }

    static func kilometers(
        from origin: CLLocationCoordinate2D?,
        to quake: Feature
    ) -> Double? {
        guard let origin,
              let lat = quake.latitude,
              let lon = quake.longitude else {
            return nil
        }
        return kilometers(fromLat: origin.latitude, fromLon: origin.longitude, toLat: lat, toLon: lon)
    }
}
