import Foundation

/// Persists delivered earthquake event IDs to guarantee each event triggers at most one local notification.
final class NotifiedEventStore: @unchecked Sendable {
    static let storageKey = "quake.notifications.deliveredEventIDs"
    static let maxStoredIDs = 500

    private let lock = NSLock()
    private let defaults: UserDefaults

    init(defaults: UserDefaults = AppSettings.sharedDefaults()) {
        self.defaults = defaults
    }

    func notifiedIDs() -> Set<String> {
        lock.lock()
        defer { lock.unlock() }
        let array = defaults.stringArray(forKey: Self.storageKey) ?? []
        return Set(array)
    }

    func contains(_ eventID: String) -> Bool {
        notifiedIDs().contains(eventID)
    }

    func markNotified(_ eventIDs: [String]) {
        guard !eventIDs.isEmpty else { return }
        lock.lock()
        defer { lock.unlock() }

        var existing = defaults.stringArray(forKey: Self.storageKey) ?? []
        var existingSet = Set(existing)
        for id in eventIDs where !existingSet.contains(id) {
            existing.append(id)
            existingSet.insert(id)
        }
        if existing.count > Self.maxStoredIDs {
            existing = Array(existing.suffix(Self.maxStoredIDs))
        }
        defaults.set(existing, forKey: Self.storageKey)
    }

    func reset() {
        lock.lock()
        defer { lock.unlock() }
        defaults.removeObject(forKey: Self.storageKey)
    }
}
