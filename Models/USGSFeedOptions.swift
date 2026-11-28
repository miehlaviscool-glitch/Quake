import Foundation

/// Magnitude filter level for USGS real-time GeoJSON summary feeds.
enum FeedMagnitudeLevel: String, CaseIterable, Identifiable, Codable, Sendable {
    case all = "all"
    case m1_0 = "1.0"
    case m2_5 = "2.5"
    case m4_5 = "4.5"
    case significant = "significant"

    var id: String { rawValue }

    var shortLabel: String {
        switch self {
        case .all: return "All"
        case .m1_0: return "M1.0+"
        case .m2_5: return "M2.5+"
        case .m4_5: return "M4.5+"
        case .significant: return "Sig."
        }
    }

    var displayLabel: String {
        switch self {
        case .all: return "All Magnitudes"
        case .m1_0: return "Magnitude 1.0+"
        case .m2_5: return "Magnitude 2.5+"
        case .m4_5: return "Magnitude 4.5+"
        case .significant: return "Significant"
        }
    }
}

/// Time window for USGS real-time GeoJSON summary feeds.
enum FeedPeriod: String, CaseIterable, Identifiable, Codable, Sendable {
    case hour
    case day
    case week
    case month

    var id: String { rawValue }

    var shortLabel: String {
        switch self {
        case .hour: return "Hour"
        case .day: return "Day"
        case .week: return "Week"
        case .month: return "Month"
        }
    }

    var displayLabel: String {
        switch self {
        case .hour: return "Past Hour"
        case .day: return "Past Day"
        case .week: return "Past 7 Days"
        case .month: return "Past 30 Days"
        }
    }
}

/// Sort ordering supported by the USGS FDSN Event Query API.
enum FDSNOrderBy: String, CaseIterable, Identifiable, Codable, Sendable {
    case time = "time"
    case timeAsc = "time-asc"
    case magnitude = "magnitude"
    case magnitudeAsc = "magnitude-asc"

    var id: String { rawValue }

    var displayLabel: String {
        switch self {
        case .time: return "Newest First"
        case .timeAsc: return "Oldest First"
        case .magnitude: return "Largest Magnitude"
        case .magnitudeAsc: return "Smallest Magnitude"
        }
    }
}

/// Parameters for querying the USGS FDSN Event Web Service (`/query` and `/count`).
struct FDSNQuery: Equatable, Hashable, Sendable {
    var startTime: Date?
    var endTime: Date?
    var minMagnitude: Double?
    var maxMagnitude: Double?
    var minDepthKm: Double?
    var maxDepthKm: Double?
    var latitude: Double?
    var longitude: Double?
    var maxRadiusKm: Double?
    var orderBy: FDSNOrderBy
    var limit: Int?

    init(
        startTime: Date? = nil,
        endTime: Date? = nil,
        minMagnitude: Double? = nil,
        maxMagnitude: Double? = nil,
        minDepthKm: Double? = nil,
        maxDepthKm: Double? = nil,
        latitude: Double? = nil,
        longitude: Double? = nil,
        maxRadiusKm: Double? = nil,
        orderBy: FDSNOrderBy = .time,
        limit: Int? = 200
    ) {
        self.startTime = startTime
        self.endTime = endTime
        self.minMagnitude = minMagnitude
        self.maxMagnitude = maxMagnitude
        self.minDepthKm = minDepthKm
        self.maxDepthKm = maxDepthKm
        self.latitude = latitude
        self.longitude = longitude
        self.maxRadiusKm = maxRadiusKm
        self.orderBy = orderBy
        self.limit = limit
    }

    func queryItems(includeFormatAndOrder: Bool) -> [URLQueryItem] {
        var items: [URLQueryItem] = [
            URLQueryItem(name: "format", value: "geojson")
        ]

        if let startTime {
            items.append(URLQueryItem(name: "starttime", value: Self.iso8601String(from: startTime)))
        }
        if let endTime {
            items.append(URLQueryItem(name: "endtime", value: Self.iso8601String(from: endTime)))
        }
        if let minMagnitude {
            items.append(URLQueryItem(name: "minmagnitude", value: Self.decimalString(minMagnitude)))
        }
        if let maxMagnitude {
            items.append(URLQueryItem(name: "maxmagnitude", value: Self.decimalString(maxMagnitude)))
        }
        if let minDepthKm {
            items.append(URLQueryItem(name: "mindepth", value: Self.decimalString(minDepthKm)))
        }
        if let maxDepthKm {
            items.append(URLQueryItem(name: "maxdepth", value: Self.decimalString(maxDepthKm)))
        }
        if let latitude, let longitude, let maxRadiusKm {
            items.append(URLQueryItem(name: "latitude", value: String(format: "%.5f", latitude)))
            items.append(URLQueryItem(name: "longitude", value: String(format: "%.5f", longitude)))
            items.append(URLQueryItem(name: "maxradiuskm", value: Self.decimalString(maxRadiusKm)))
        }

        if includeFormatAndOrder {
            items.append(URLQueryItem(name: "orderby", value: orderBy.rawValue))
            if let limit, limit > 0 {
                items.append(URLQueryItem(name: "limit", value: String(limit)))
            }
        }

        return items
    }

    private static func iso8601String(from date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: date)
    }

    private static func decimalString(_ value: Double) -> String {
        if (value * 10).rounded() == value * 10 {
            return String(format: "%.1f", value)
        }
        return String(format: "%.2f", value)
    }
}

/// JSON response from `/fdsnws/event/1/count?format=geojson`.
struct FDSNCountResponse: Codable, Equatable, Sendable {
    let count: Int
    let maxAllowed: Int?
}
