import Foundation

/// Compact Codable earthquake item shared between the main Quake app and WidgetKit extension
/// through the App Group container (`group.com.miehlav.quake`).
struct WidgetQuakeItem: Codable, Identifiable, Equatable, Sendable {
    let id: String
    let magnitude: Double?
    let place: String
    let date: Date?
    let depthKm: Double?
    let distanceKm: Double?
    let isTsunamiWarning: Bool

    var severity: MagnitudeSeverity {
        MagnitudeSeverity(magnitude: magnitude)
    }

    var formattedMagnitude: String {
        guard let magnitude else { return "—" }
        return String(format: "%.1f", magnitude)
    }
}

struct WidgetQuakeSnapshot: Codable, Equatable, Sendable {
    let updatedAt: Date
    let unit: DistanceUnit
    let latestSignificant: WidgetQuakeItem?
    let nearbyQuakes: [WidgetQuakeItem]

    static let placeholder = WidgetQuakeSnapshot(
        updatedAt: Date(),
        unit: .kilometers,
        latestSignificant: WidgetQuakeItem(
            id: "placeholder-sig",
            magnitude: 6.2,
            place: "42 km WSW of Ferndale, CA",
            date: Date().addingTimeInterval(-900),
            depthKm: 16.4,
            distanceKm: 185,
            isTsunamiWarning: false
        ),
        nearbyQuakes: [
            WidgetQuakeItem(
                id: "placeholder-1",
                magnitude: 4.3,
                place: "14 km NE of San Jose, CA",
                date: Date().addingTimeInterval(-720),
                depthKm: 9.2,
                distanceKm: 34,
                isTsunamiWarning: false
            ),
            WidgetQuakeItem(
                id: "placeholder-2",
                magnitude: 3.1,
                place: "8 km S of Hollister, CA",
                date: Date().addingTimeInterval(-3600),
                depthKm: 11.8,
                distanceKm: 82,
                isTsunamiWarning: false
            ),
            WidgetQuakeItem(
                id: "placeholder-3",
                magnitude: 5.4,
                place: "56 km W of Petrolia, CA",
                date: Date().addingTimeInterval(-7200),
                depthKm: 20.1,
                distanceKm: 245,
                isTsunamiWarning: false
            )
        ]
    )
}

/// Reads and writes `WidgetQuakeSnapshot` through the shared App Group UserDefaults.
final class WidgetSnapshotStore: @unchecked Sendable {
    static let snapshotKey = "quake.widget.snapshot.v1"

    private let defaults: UserDefaults

    init(suiteName: String? = AppIdentifiers.current.appGroupID) {
        if let suiteName, let groupDefaults = UserDefaults(suiteName: suiteName) {
            self.defaults = groupDefaults
        } else {
            self.defaults = .standard
        }
    }

    init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    func save(_ snapshot: WidgetQuakeSnapshot) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .millisecondsSince1970
        if let data = try? encoder.encode(snapshot) {
            defaults.set(data, forKey: Self.snapshotKey)
        }
    }

    func load() -> WidgetQuakeSnapshot? {
        guard let data = defaults.data(forKey: Self.snapshotKey) else {
            return nil
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
        return try? decoder.decode(WidgetQuakeSnapshot.self, from: data)
    }

    func clear() {
        defaults.removeObject(forKey: Self.snapshotKey)
    }
}
