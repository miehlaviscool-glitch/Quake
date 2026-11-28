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

/// Consistent, locale-aware formatting helpers for earthquake metadata.
enum QuakeFormatters {
    static func relativeTime(from date: Date?, relativeTo now: Date = Date()) -> String {
        guard let date else { return "Unknown time" }
        let elapsed = now.timeIntervalSince(date)
        if elapsed >= 0, elapsed < 60 {
            return "Just now"
        }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: now)
    }

    static func depth(_ depthKm: Double?, unit: DistanceUnit = .kilometers) -> String {
        guard let depthKm else { return "Depth N/A" }
        let value = unit.convert(kilometers: depthKm)
        return String(format: "%.1f %@ deep", value, unit.symbol)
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
}
