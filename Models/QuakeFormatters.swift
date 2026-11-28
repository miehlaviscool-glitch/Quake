import Foundation

/// User-selectable distance and depth measurement unit system.
enum DistanceUnit: String, CaseIterable, Identifiable, Codable, Sendable {
    case kilometers
    case miles

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .kilometers: return "km"
        case .miles: return "mi"
        }
    }

    var displayName: String {
        switch self {
        case .kilometers: return "Kilometers (km)"
        case .miles: return "Miles (mi)"
        }
    }

    func convert(kilometers: Double) -> Double {
        switch self {
        case .kilometers:
            return kilometers
        case .miles:
            return kilometers * 0.621371
        }
    }
}

/// Thread-safe cached formatters to avoid repeated `DateFormatter` allocations while scrolling.
private final class CachedFormatterBox: @unchecked Sendable {
    static let shared = CachedFormatterBox()

    private let lock = NSLock()
    private let relativeFormatter: RelativeDateTimeFormatter
    private let localFormatter: DateFormatter
    private let utcFormatter: DateFormatter

    private init() {
        let rel = RelativeDateTimeFormatter()
        rel.unitsStyle = .abbreviated
        self.relativeFormatter = rel

        let local = DateFormatter()
        local.dateStyle = .medium
        local.timeStyle = .medium
        self.localFormatter = local

        let utc = DateFormatter()
        utc.dateFormat = "yyyy-MM-dd HH:mm:ss 'UTC'"
        utc.locale = Locale(identifier: "en_US_POSIX")
        utc.timeZone = TimeZone(secondsFromGMT: 0)
        self.utcFormatter = utc
    }

    func relativeString(for date: Date, relativeTo now: Date) -> String {
        lock.lock()
        defer { lock.unlock() }
        return relativeFormatter.localizedString(for: date, relativeTo: now)
    }

    func localString(for date: Date, timeZone: TimeZone) -> String {
        lock.lock()
        defer { lock.unlock() }
        localFormatter.timeZone = timeZone
        return localFormatter.string(from: date)
    }

    func utcString(for date: Date) -> String {
        lock.lock()
        defer { lock.unlock() }
        return utcFormatter.string(from: date)
    }
}

/// Consistent, locale-aware formatting helpers for earthquake metadata.
enum QuakeFormatters {
    static func relativeTime(from date: Date?, relativeTo now: Date = Date()) -> String {
        guard let date else { return "Unknown time" }
        let elapsed = now.timeIntervalSince(date)
        if elapsed >= 0, elapsed < 60 {
            return "Just now"
        }
        return CachedFormatterBox.shared.relativeString(for: date, relativeTo: now)
    }

    static func localTimestamp(from date: Date?, timeZone: TimeZone = .current) -> String {
        guard let date else { return "Unknown" }
        return CachedFormatterBox.shared.localString(for: date, timeZone: timeZone)
    }

    static func utcTimestamp(from date: Date?) -> String {
        guard let date else { return "Unknown" }
        return CachedFormatterBox.shared.utcString(for: date)
    }

    static func depth(_ depthKm: Double?, unit: DistanceUnit = .kilometers) -> String {
        guard let depthKm else { return "Depth N/A" }
        let value = unit.convert(kilometers: depthKm)
        return String(format: "%.1f %@ deep", value, unit.symbol)
    }

    static func depthShort(_ depthKm: Double?, unit: DistanceUnit = .kilometers) -> String {
        guard let depthKm else { return "N/A" }
        let value = unit.convert(kilometers: depthKm)
        return String(format: "%.1f %@", value, unit.symbol)
    }

    static func distance(_ distanceKm: Double?, unit: DistanceUnit = .kilometers) -> String? {
        guard let distanceKm else { return nil }
        let value = unit.convert(kilometers: distanceKm)
        if value < 10 {
            return String(format: "%.1f %@ away", value, unit.symbol)
        }
        return String(format: "%.0f %@ away", value.rounded(), unit.symbol)
    }

    static func coordinates(latitude: Double?, longitude: Double?) -> String {
        guard let latitude, let longitude else { return "Unavailable" }
        let latDir = latitude >= 0 ? "N" : "S"
        let lonDir = longitude >= 0 ? "E" : "W"
        return String(format: "%.4f° %@, %.4f° %@", abs(latitude), latDir, abs(longitude), lonDir)
    }

    /// Formats a Modified Mercalli Intensity (MMI) or Community Decimal Intensity (CDI) value
    /// with its corresponding Roman numeral and human-readable intensity label.
    static func intensityDescription(_ value: Double?) -> String? {
        guard let value else { return nil }
        let level = max(1, min(10, Int(value.rounded())))
        let roman: String
        let descriptor: String
        switch level {
        case 1: roman = "I"; descriptor = "Not Felt"
        case 2: roman = "II"; descriptor = "Weak"
        case 3: roman = "III"; descriptor = "Weak"
        case 4: roman = "IV"; descriptor = "Light"
        case 5: roman = "V"; descriptor = "Moderate"
        case 6: roman = "VI"; descriptor = "Strong"
        case 7: roman = "VII"; descriptor = "Very Strong"
        case 8: roman = "VIII"; descriptor = "Severe"
        case 9: roman = "IX"; descriptor = "Violent"
        default: roman = "X+"; descriptor = "Extreme"
        }
        return "\(roman) (\(String(format: "%.1f", value))) · \(descriptor)"
    }

    static func shareText(for quake: Feature, unit: DistanceUnit = .kilometers) -> String {
        var lines: [String] = [
            "M \(quake.formattedMagnitude) Earthquake — \(quake.displayPlace)",
            "Time: \(utcTimestamp(from: quake.date))",
            "Depth: \(depthShort(quake.depthKm, unit: unit))",
            "Coordinates: \(coordinates(latitude: quake.latitude, longitude: quake.longitude))"
        ]
        if quake.isTsunamiWarning {
            lines.append("Tsunami advisory issued")
        }
        if let url = quake.eventURL {
            lines.append(url.absoluteString)
        }
        return lines.joined(separator: "\n")
    }
}
