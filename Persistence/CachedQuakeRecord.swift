import Foundation
import SwiftData

@Model
final class CachedQuakeRecord {
    @Attribute(.unique) var eventID: String
    var magnitude: Double?
    var place: String
    var timeMs: Int64?
    var updatedMs: Int64?
    var latitude: Double?
    var longitude: Double?
    var depthKm: Double?
    var tsunami: Int?
    var alertRaw: String?
    var felt: Int?
    var cdi: Double?
    var mmi: Double?
    var magType: String?
    var status: String?
    var eventURLString: String?
    var detailURLString: String?
    var cachedAt: Date

    init(
        eventID: String,
        magnitude: Double?,
        place: String,
        timeMs: Int64?,
        updatedMs: Int64?,
        latitude: Double?,
        longitude: Double?,
        depthKm: Double?,
        tsunami: Int?,
        alertRaw: String?,
        felt: Int?,
        cdi: Double?,
        mmi: Double?,
        magType: String?,
        status: String?,
        eventURLString: String?,
        detailURLString: String?,
        cachedAt: Date = Date()
    ) {
        self.eventID = eventID
        self.magnitude = magnitude
        self.place = place
        self.timeMs = timeMs
        self.updatedMs = updatedMs
        self.latitude = latitude
        self.longitude = longitude
        self.depthKm = depthKm
        self.tsunami = tsunami
        self.alertRaw = alertRaw
        self.felt = felt
        self.cdi = cdi
        self.mmi = mmi
        self.magType = magType
        self.status = status
        self.eventURLString = eventURLString
        self.detailURLString = detailURLString
        self.cachedAt = cachedAt
    }

    convenience init(feature: Feature, cachedAt: Date = Date()) {
        self.init(
            eventID: feature.id,
            magnitude: feature.magnitude,
            place: feature.displayPlace,
            timeMs: feature.properties.time,
            updatedMs: feature.properties.updated,
            latitude: feature.latitude,
            longitude: feature.longitude,
            depthKm: feature.depthKm,
            tsunami: feature.properties.tsunami,
            alertRaw: feature.properties.alert?.rawValue,
            felt: feature.properties.felt,
            cdi: feature.properties.cdi,
            mmi: feature.properties.mmi,
            magType: feature.properties.magType,
            status: feature.properties.status,
            eventURLString: feature.properties.url,
            detailURLString: feature.properties.detail,
            cachedAt: cachedAt
        )
    }

    func toFeature() -> Feature {
        var coords: [Double] = []
        if let lon = longitude, let lat = latitude {
            coords = [lon, lat]
            if let depthKm {
                coords.append(depthKm)
            }
        }
        return Feature(
            id: eventID,
            type: "Feature",
            properties: Properties(
                mag: magnitude,
                place: place,
                time: timeMs,
                updated: updatedMs,
                tz: nil,
                url: eventURLString,
                detail: detailURLString,
                felt: felt,
                cdi: cdi,
                mmi: mmi,
                alert: alertRaw.flatMap { PagerAlert(rawValue: $0) },
                status: status,
                tsunami: tsunami,
                sig: nil,
                net: nil,
                code: nil,
                ids: nil,
                sources: nil,
                types: nil,
                nst: nil,
                dmin: nil,
                rms: nil,
                gap: nil,
                magType: magType,
                type: "earthquake",
                title: nil
            ),
            geometry: Geometry(type: "Point", coordinates: coords)
        )
    }
}
