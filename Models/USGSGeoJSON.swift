import Foundation
import SwiftUI

/// Top-level USGS GeoJSON FeatureCollection payload.
struct FeatureCollection: Codable, Equatable, Sendable {
    let type: String
    let metadata: FeedMetadata
    let features: [Feature]
    let bbox: [Double]?
}

/// Metadata attached to a USGS GeoJSON feed or FDSN query response.
struct FeedMetadata: Codable, Equatable, Sendable {
    let generated: Int64
    let url: String?
    let title: String?
    let status: Int?
    let api: String?
    let count: Int?

    var generatedDate: Date {
        Date(timeIntervalSince1970: Double(generated) / 1000.0)
    }
}

/// Individual earthquake event feature from a USGS GeoJSON response.
struct Feature: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let type: String
    let properties: Properties
    let geometry: Geometry

    /// Event origin timestamp converted from Unix epoch milliseconds.
    var date: Date? {
        guard let time = properties.time else { return nil }
        return Date(timeIntervalSince1970: Double(time) / 1000.0)
    }

    /// Last-updated timestamp converted from Unix epoch milliseconds.
    var updatedDate: Date? {
        guard let updated = properties.updated else { return nil }
        return Date(timeIntervalSince1970: Double(updated) / 1000.0)
    }

    var magnitude: Double? { properties.mag }

    var severity: MagnitudeSeverity {
        MagnitudeSeverity(magnitude: properties.mag)
    }

    var displayPlace: String {
        let trimmed = properties.place?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? "Unknown Location" : trimmed
    }

    var formattedMagnitude: String {
        guard let mag = properties.mag else { return "—" }
        return String(format: "%.1f", mag)
    }

    var isTsunamiWarning: Bool {
        properties.tsunami == 1
    }

    var latitude: Double? { geometry.latitude }
    var longitude: Double? { geometry.longitude }
    var depthKm: Double? { geometry.depthKm }

    var eventURL: URL? {
        guard let urlString = properties.url else { return nil }
        return URL(string: urlString)
    }

    var detailURL: URL? {
        guard let urlString = properties.detail else { return nil }
        return URL(string: urlString)
    }
}

/// Event properties returned by USGS summary feeds and FDSN queries.
/// Nullable fields (`mag`, `felt`, `cdi`, `mmi`, `alert`, etc.) are decoded safely as optionals.
struct Properties: Codable, Hashable, Sendable {
    let mag: Double?
    let place: String?
    let time: Int64?
    let updated: Int64?
    let tz: Int?
    let url: String?
    let detail: String?
    let felt: Int?
    let cdi: Double?
    let mmi: Double?
    let alert: PagerAlert?
    let status: String?
    let tsunami: Int?
    let sig: Int?
    let net: String?
    let code: String?
    let ids: String?
    let sources: String?
    let types: String?
    let nst: Int?
    let dmin: Double?
    let rms: Double?
    let gap: Double?
    let magType: String?
    let type: String?
    let title: String?
}

/// GeoJSON Point geometry. USGS encodes coordinates as `[longitude, latitude, depthKm]`.
struct Geometry: Codable, Hashable, Sendable {
    let type: String
    let coordinates: [Double]

    var longitude: Double? {
        coordinates.indices.contains(0) ? coordinates[0] : nil
    }

    var latitude: Double? {
        coordinates.indices.contains(1) ? coordinates[1] : nil
    }

    var depthKm: Double? {
        coordinates.indices.contains(2) ? coordinates[2] : nil
    }
}

/// USGS PAGER economic/fatality impact alert level.
/// Decodes unknown future strings safely as `nil` via `init(from:)` wrapper or `.unknown`.
enum PagerAlert: String, CaseIterable, Hashable, Sendable, Codable {
    case green
    case yellow
    case orange
    case red

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self).lowercased()
        guard let value = PagerAlert(rawValue: raw) else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Unsupported PAGER alert level: \(raw)"
            )
        }
        self = value
    }

    var displayName: String {
        rawValue.capitalized
    }

    var color: Color {
        switch self {
        case .green: return .green
        case .yellow: return .yellow
        case .orange: return .orange
        case .red: return .red
        }
    }

    var summaryDescription: String {
        switch self {
        case .green:
            return "Little or no impact expected."
        case .yellow:
            return "Localized impact possible; regional response may be needed."
        case .orange:
            return "Significant impact likely; regional or national response needed."
        case .red:
            return "Extensive impact likely; national or international response needed."
        }
    }
}

/// Safe decoding for `Properties` so an unexpected future `alert` string never fails the whole feed.
extension Properties {
    enum CodingKeys: String, CodingKey {
        case mag, place, time, updated, tz, url, detail, felt, cdi, mmi, alert
        case status, tsunami, sig, net, code, ids, sources, types, nst, dmin
        case rms, gap, magType, type, title
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        mag = try c.decodeIfPresent(Double.self, forKey: .mag)
        place = try c.decodeIfPresent(String.self, forKey: .place)
        time = try c.decodeIfPresent(Int64.self, forKey: .time)
        updated = try c.decodeIfPresent(Int64.self, forKey: .updated)
        tz = try c.decodeIfPresent(Int.self, forKey: .tz)
        url = try c.decodeIfPresent(String.self, forKey: .url)
        detail = try c.decodeIfPresent(String.self, forKey: .detail)
        felt = try c.decodeIfPresent(Int.self, forKey: .felt)
        cdi = try c.decodeIfPresent(Double.self, forKey: .cdi)
        mmi = try c.decodeIfPresent(Double.self, forKey: .mmi)
        if let alertString = try c.decodeIfPresent(String.self, forKey: .alert) {
            alert = PagerAlert(rawValue: alertString.lowercased())
        } else {
            alert = nil
        }
        status = try c.decodeIfPresent(String.self, forKey: .status)
        tsunami = try c.decodeIfPresent(Int.self, forKey: .tsunami)
        sig = try c.decodeIfPresent(Int.self, forKey: .sig)
        net = try c.decodeIfPresent(String.self, forKey: .net)
        code = try c.decodeIfPresent(String.self, forKey: .code)
        ids = try c.decodeIfPresent(String.self, forKey: .ids)
        sources = try c.decodeIfPresent(String.self, forKey: .sources)
        types = try c.decodeIfPresent(String.self, forKey: .types)
        nst = try c.decodeIfPresent(Int.self, forKey: .nst)
        dmin = try c.decodeIfPresent(Double.self, forKey: .dmin)
        rms = try c.decodeIfPresent(Double.self, forKey: .rms)
        gap = try c.decodeIfPresent(Double.self, forKey: .gap)
        magType = try c.decodeIfPresent(String.self, forKey: .magType)
        type = try c.decodeIfPresent(String.self, forKey: .type)
        title = try c.decodeIfPresent(String.self, forKey: .title)
    }
}

// MARK: - Full Event Detail Payload (`properties.detail`)

/// Full GeoJSON event detail returned by `feature.properties.detail`.
struct EventDetail: Codable, Identifiable, Equatable, Sendable {
    let id: String
    let type: String
    let properties: EventDetailProperties
    let geometry: Geometry

    var hasShakeMap: Bool {
        !(properties.products?["shakemap"] ?? []).isEmpty
    }

    var hasDYFI: Bool {
        !(properties.products?["dyfi"] ?? []).isEmpty
    }

    var hasPagerProduct: Bool {
        !(properties.products?["losspager"] ?? []).isEmpty
    }

    var shakeMapMaxMMI: Double? {
        guard let raw = properties.products?["shakemap"]?.first?.properties?["maxmmi"] else {
            return nil
        }
        return Double(raw)
    }

    var dyfiMaxCDI: Double? {
        guard let raw = properties.products?["dyfi"]?.first?.properties?["maxmmi"] else {
            return nil
        }
        return Double(raw)
    }

    var dyfiResponseCount: Int? {
        guard let raw = properties.products?["dyfi"]?.first?.properties?["numResp"] else {
            return nil
        }
        return Int(raw)
    }

    var pagerPopulationExposed: String? {
        properties.products?["losspager"]?.first?.properties?["maxmmi"]
    }
}

struct EventDetailProperties: Codable, Equatable, Sendable {
    let mag: Double?
    let place: String?
    let time: Int64?
    let updated: Int64?
    let url: String?
    let felt: Int?
    let cdi: Double?
    let mmi: Double?
    let alert: PagerAlert?
    let status: String?
    let tsunami: Int?
    let sig: Int?
    let magType: String?
    let type: String?
    let title: String?
    let products: [String: [EventProduct]]?

    enum CodingKeys: String, CodingKey {
        case mag, place, time, updated, url, felt, cdi, mmi, alert
        case status, tsunami, sig, magType, type, title, products
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        mag = try c.decodeIfPresent(Double.self, forKey: .mag)
        place = try c.decodeIfPresent(String.self, forKey: .place)
        time = try c.decodeIfPresent(Int64.self, forKey: .time)
        updated = try c.decodeIfPresent(Int64.self, forKey: .updated)
        url = try c.decodeIfPresent(String.self, forKey: .url)
        felt = try c.decodeIfPresent(Int.self, forKey: .felt)
        cdi = try c.decodeIfPresent(Double.self, forKey: .cdi)
        mmi = try c.decodeIfPresent(Double.self, forKey: .mmi)
        if let alertString = try c.decodeIfPresent(String.self, forKey: .alert) {
            alert = PagerAlert(rawValue: alertString.lowercased())
        } else {
            alert = nil
        }
        status = try c.decodeIfPresent(String.self, forKey: .status)
        tsunami = try c.decodeIfPresent(Int.self, forKey: .tsunami)
        sig = try c.decodeIfPresent(Int.self, forKey: .sig)
        magType = try c.decodeIfPresent(String.self, forKey: .magType)
        type = try c.decodeIfPresent(String.self, forKey: .type)
        title = try c.decodeIfPresent(String.self, forKey: .title)
        products = try c.decodeIfPresent([String: [EventProduct]].self, forKey: .products)
    }
}

struct EventProduct: Codable, Equatable, Sendable {
    let id: String?
    let type: String?
    let code: String?
    let source: String?
    let updateTime: Int64?
    let status: String?
    let properties: [String: String]?
}
