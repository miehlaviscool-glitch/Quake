import Foundation
import SwiftData

@Model
final class SavedLocation {
    var id: UUID
    var name: String
    var subtitle: String
    var latitude: Double
    var longitude: Double
    var radiusKm: Double
    var alertEnabled: Bool
    var createdAt: Date

    init(
        id: UUID = UUID(),
        name: String,
        subtitle: String = "",
        latitude: Double,
        longitude: Double,
        radiusKm: Double = 250,
        alertEnabled: Bool = true,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.subtitle = subtitle
        self.latitude = latitude
        self.longitude = longitude
        self.radiusKm = radiusKm
        self.alertEnabled = alertEnabled
        self.createdAt = createdAt
    }
}

/// Lightweight Sendable snapshot of a `SavedLocation` used by background refresh tasks, widgets, and matchers.
struct SavedLocationSnapshot: Codable, Identifiable, Equatable, Sendable {
    let id: UUID
    let name: String
    let subtitle: String
    let latitude: Double
    let longitude: Double
    let radiusKm: Double
    let alertEnabled: Bool

    init(
        id: UUID = UUID(),
        name: String,
        subtitle: String = "",
        latitude: Double,
        longitude: Double,
        radiusKm: Double = 250,
        alertEnabled: Bool = true
    ) {
        self.id = id
        self.name = name
        self.subtitle = subtitle
        self.latitude = latitude
        self.longitude = longitude
        self.radiusKm = radiusKm
        self.alertEnabled = alertEnabled
    }

    init(location: SavedLocation) {
        self.id = location.id
        self.name = location.name
        self.subtitle = location.subtitle
        self.latitude = location.latitude
        self.longitude = location.longitude
        self.radiusKm = location.radiusKm
        self.alertEnabled = location.alertEnabled
    }
}
