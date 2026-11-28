import CryptoKit
import Foundation

/// Stored payload with its fetch timestamp for cadence enforcement and disk persistence.
struct CachedPayload: Codable, Sendable {
    let storedAt: Date
    let data: Data
}

/// Thread-safe two-tier (in-memory + on-disk) cache that enforces USGS's 60-second feed cadence.
actor ResponseCache {
    static let defaultMinimumRefreshInterval: TimeInterval = 60

    private var memoryStore: [String: CachedPayload] = [:]
    private let diskDirectory: URL?
    private let fileManager: FileManager
    private let minimumRefreshInterval: TimeInterval
    private let nowProvider: @Sendable () -> Date

    init(
        diskDirectory: URL? = ResponseCache.defaultDiskDirectory(),
        minimumRefreshInterval: TimeInterval = ResponseCache.defaultMinimumRefreshInterval,
        nowProvider: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.diskDirectory = diskDirectory
        self.fileManager = FileManager.default
        self.minimumRefreshInterval = minimumRefreshInterval
        self.nowProvider = nowProvider
        if let diskDirectory {
            try? fileManager.createDirectory(at: diskDirectory, withIntermediateDirectories: true)
        }
    }

    /// Returns cached bytes if they are still within the minimum refresh interval (fresh).
    func freshData(forKey key: String) -> Data? {
        guard let entry = loadEntry(forKey: key) else { return nil }
        let age = nowProvider().timeIntervalSince(entry.storedAt)
        guard age >= 0, age < minimumRefreshInterval else {
            return nil
        }
        return entry.data
    }

    /// Returns cached bytes regardless of age (useful for offline fallback).
    func staleData(forKey key: String) -> CachedPayload? {
        loadEntry(forKey: key)
    }

    /// Persists bytes to memory and disk with the current timestamp.
    func store(_ data: Data, forKey key: String) {
        let entry = CachedPayload(storedAt: nowProvider(), data: data)
        memoryStore[key] = entry
        writeToDisk(entry, forKey: key)
    }

    /// Clears all in-memory and on-disk cached payloads.
    func clearAll() {
        memoryStore.removeAll()
        guard let diskDirectory else { return }
        if let files = try? fileManager.contentsOfDirectory(
            at: diskDirectory,
            includingPropertiesForKeys: nil
        ) {
            for file in files {
                try? fileManager.removeItem(at: file)
            }
        }
    }

    /// Total disk usage of cached responses in bytes.
    func diskSizeBytes() -> Int64 {
        guard let diskDirectory else { return 0 }
        guard let files = try? fileManager.contentsOfDirectory(
            at: diskDirectory,
            includingPropertiesForKeys: [.fileSizeKey]
        ) else {
            return 0
        }
        var total: Int64 = 0
        for file in files {
            if let values = try? file.resourceValues(forKeys: [.fileSizeKey]),
               let fileSize = values.fileSize {
                total += Int64(fileSize)
            }
        }
        return total
    }

    // MARK: - Private

    private func loadEntry(forKey key: String) -> CachedPayload? {
        if let inMemory = memoryStore[key] {
            return inMemory
        }
        guard let diskEntry = readFromDisk(forKey: key) else {
            return nil
        }
        memoryStore[key] = diskEntry
        return diskEntry
    }

    private func fileURL(forKey key: String) -> URL? {
        guard let diskDirectory else { return nil }
        let digest = SHA256.hash(data: Data(key.utf8))
        let filename = digest.map { String(format: "%02x", $0) }.joined()
        return diskDirectory.appendingPathComponent("\(filename).json")
    }

    private func writeToDisk(_ entry: CachedPayload, forKey key: String) {
        guard let url = fileURL(forKey: key) else { return }
        if let dir = diskDirectory, !fileManager.fileExists(atPath: dir.path) {
            try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .millisecondsSince1970
        if let encoded = try? encoder.encode(entry) {
            try? encoded.write(to: url, options: .atomic)
        }
    }

    private func readFromDisk(forKey key: String) -> CachedPayload? {
        guard let url = fileURL(forKey: key),
              let raw = try? Data(contentsOf: url) else {
            return nil
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
        return try? decoder.decode(CachedPayload.self, from: raw)
    }

    static func defaultDiskDirectory() -> URL? {
        FileManager.default
            .urls(for: .cachesDirectory, in: .userDomainMask)
            .first?
            .appendingPathComponent("QuakeAPICache", isDirectory: true)
    }
}
