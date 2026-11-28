import Foundation
import SwiftData

/// Creates and manages the SwiftData `ModelContainer` and shared App Group snapshots.
enum QuakeModelContainer {
    static let schema = Schema([
        SavedLocation.self,
        CachedQuakeRecord.self
    ])

    static func makeContainer(inMemory: Bool = false) -> ModelContainer {
        if inMemory {
            let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
            do {
                return try ModelContainer(for: schema, configurations: [config])
            } catch {
                preconditionFailure("Unable to initialize in-memory SwiftData ModelContainer: \(error)")
            }
        }

        if let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            try? FileManager.default.createDirectory(at: appSupport, withIntermediateDirectories: true)
            let storeURL = appSupport.appendingPathComponent("Quake.store")
            let config = ModelConfiguration(schema: schema, url: storeURL)
            if let container = try? ModelContainer(for: schema, configurations: [config]) {
                return container
            }
        }

        // Fallback to in-memory store if on-disk container creation fails.
        let fallbackConfig = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        do {
            return try ModelContainer(for: schema, configurations: [fallbackConfig])
        } catch {
            preconditionFailure("Unable to initialize SwiftData ModelContainer: \(error)")
        }
    }

    @MainActor
    static func cacheFeatures(_ features: [Feature], in context: ModelContext, maxCount: Int = 200) {
        let slice = Array(features.prefix(maxCount))
        for feature in slice {
            let record = CachedQuakeRecord(feature: feature)
            context.insert(record)
        }
        try? context.save()
    }

    @MainActor
    static func clearCachedQuakes(in context: ModelContext) {
        try? context.delete(model: CachedQuakeRecord.self)
        try? context.save()
    }
}

/// Persists lightweight snapshots into the shared App Group (falling back to `.standard` if unavailable)
/// so background refresh tasks and WidgetKit extensions can read saved locations and settings safely.
final class SharedPreferencesStore: Sendable {
    static let savedLocationsKey = "quake.shared.savedLocations"

    private let suiteName: String?

    init(suiteName: String? = AppIdentifiers.current.appGroupID) {
        self.suiteName = suiteName
    }

    private func resolveDefaults() -> UserDefaults {
        if let suiteName, let groupDefaults = UserDefaults(suiteName: suiteName) {
            return groupDefaults
        }
        return .standard
    }

    func saveLocationSnapshots(_ snapshots: [SavedLocationSnapshot]) {
        if let encoded = try? JSONEncoder().encode(snapshots) {
            resolveDefaults().set(encoded, forKey: Self.savedLocationsKey)
        }
    }

    func loadLocationSnapshots() -> [SavedLocationSnapshot] {
        guard let data = resolveDefaults().data(forKey: Self.savedLocationsKey),
              let decoded = try? JSONDecoder().decode([SavedLocationSnapshot].self, from: data) else {
            return []
        }
        return decoded
    }
}

/// Matches earthquakes within a saved location's configured monitoring radius.
enum SavedLocationActivityMatcher {
    struct NearbyQuake: Identifiable, Hashable, Sendable {
        let quake: Feature
        let distanceKm: Double

        var id: String { quake.id }
    }

    static func nearbyQuakes(
        for location: SavedLocationSnapshot,
        in features: [Feature],
        overrideRadiusKm: Double? = nil
    ) -> [NearbyQuake] {
        let radius = overrideRadiusKm ?? location.radiusKm
        return features.compactMap { feature -> NearbyQuake? in
            guard let lat = feature.latitude, let lon = feature.longitude else { return nil }
            let distance = GeoDistance.kilometers(
                fromLat: location.latitude,
                fromLon: location.longitude,
                toLat: lat,
                toLon: lon
            )
            guard distance <= radius else { return nil }
            return NearbyQuake(quake: feature, distanceKm: distance)
        }
        .sorted { lhs, rhs in
            (lhs.quake.properties.time ?? 0) > (rhs.quake.properties.time ?? 0)
        }
    }
}
