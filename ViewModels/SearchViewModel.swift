import CoreLocation
import Foundation
import MapKit
import Observation

enum SearchSortOption: String, CaseIterable, Identifiable, Sendable {
    case newest
    case oldest
    case largestMagnitude
    case smallestMagnitude
    case closest

    var id: String { rawValue }

    var label: String {
        switch self {
        case .newest: return "Newest First"
        case .oldest: return "Oldest First"
        case .largestMagnitude: return "Largest Magnitude"
        case .smallestMagnitude: return "Smallest Magnitude"
        case .closest: return "Closest First"
        }
    }

    var fdsnOrderBy: FDSNOrderBy {
        switch self {
        case .newest, .closest: return .time
        case .oldest: return .timeAsc
        case .largestMagnitude: return .magnitude
        case .smallestMagnitude: return .magnitudeAsc
        }
    }
}

enum RadiusOriginMode: String, CaseIterable, Identifiable, Sendable {
    case anywhere
    case currentLocation
    case customPoint

    var id: String { rawValue }

    var label: String {
        switch self {
        case .anywhere: return "Global"
        case .currentLocation: return "Near Me"
        case .customPoint: return "Custom Point"
        }
    }
}

@MainActor
@Observable
final class SearchViewModel {
    static let largeQueryWarningThreshold = 500
    static let defaultFetchLimit = 200

    // Filter state
    var startDate: Date
    var endDate: Date
    var minMagnitude: Double = 2.5
    var maxMagnitude: Double = 9.5
    var useDepthFilter = false
    var minDepthKm: Double = 0
    var maxDepthKm: Double = 300
    var radiusOriginMode: RadiusOriginMode = .anywhere
    var customLatitude: Double = 37.7749
    var customLongitude: Double = -122.4194
    var customLocationLabel: String = "San Francisco, CA"
    var maxRadiusKm: Double = 500
    var sortOption: SearchSortOption = .newest

    // Place lookup state
    var placeSearchText = ""
    var placeSearchError: String?
    var isSearchingPlace = false

    // Results state
    var results: [Feature] = []
    var totalMatchingCount: Int?
    var requiresLargeQueryConfirmation = false
    var isLoading = false
    var hasSearched = false
    var error: APIError?

    private let client: USGSClientProtocol

    init(client: USGSClientProtocol, now: Date = Date()) {
        self.client = client
        self.endDate = now
        self.startDate = Calendar.current.date(byAdding: .day, value: -7, to: now) ?? now.addingTimeInterval(-7 * 86_400)
    }

    func buildFDSNQuery(userCoordinate: CLLocationCoordinate2D?) -> FDSNQuery {
        let effectiveStart = min(startDate, endDate)
        let effectiveEnd = max(startDate, endDate)
        let effectiveMinMag = min(minMagnitude, maxMagnitude)
        let effectiveMaxMag = max(minMagnitude, maxMagnitude)

        var lat: Double?
        var lon: Double?
        var radius: Double?

        switch radiusOriginMode {
        case .anywhere:
            break
        case .currentLocation:
            if let userCoordinate {
                lat = userCoordinate.latitude
                lon = userCoordinate.longitude
                radius = maxRadiusKm
            }
        case .customPoint:
            lat = customLatitude
            lon = customLongitude
            radius = maxRadiusKm
        }

        return FDSNQuery(
            startTime: effectiveStart,
            endTime: effectiveEnd,
            minMagnitude: effectiveMinMag,
            maxMagnitude: effectiveMaxMag,
            minDepthKm: useDepthFilter ? min(minDepthKm, maxDepthKm) : nil,
            maxDepthKm: useDepthFilter ? max(minDepthKm, maxDepthKm) : nil,
            latitude: lat,
            longitude: lon,
            maxRadiusKm: radius,
            orderBy: sortOption.fdsnOrderBy,
            limit: Self.defaultFetchLimit
        )
    }

    /// Runs `/count` first to guard against oversized FDSN queries, then fetches `/query` unless confirmation is needed.
    func search(userCoordinate: CLLocationCoordinate2D?, confirmLargeQuery: Bool = false) async {
        if radiusOriginMode == .currentLocation && userCoordinate == nil {
            error = .unknown("Current location is unavailable. Enable Location Services or choose a custom point.")
            return
        }

        isLoading = true
        error = nil
        requiresLargeQueryConfirmation = false

        let query = buildFDSNQuery(userCoordinate: userCoordinate)

        do {
            let countResponse = try await client.queryCount(query)
            totalMatchingCount = countResponse.count

            if countResponse.count == 0 {
                results = []
                hasSearched = true
                isLoading = false
                return
            }

            if countResponse.count > Self.largeQueryWarningThreshold && !confirmLargeQuery {
                requiresLargeQueryConfirmation = true
                isLoading = false
                return
            }

            let collection = try await client.queryEvents(query, forceRefresh: false)
            results = applyClientSorting(collection.features, userCoordinate: userCoordinate)
            hasSearched = true
        } catch {
            let mapped = APIError.map(error)
            if mapped != .cancelled {
                self.error = mapped
            }
        }

        isLoading = false
    }

    func lookupCustomPlace() async {
        let trimmed = placeSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        isSearchingPlace = true
        placeSearchError = nil

        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = trimmed
        let search = MKLocalSearch(request: request)

        do {
            let response = try await search.start()
            if let item = response.mapItems.first {
                let coord = item.placemark.coordinate
                customLatitude = coord.latitude
                customLongitude = coord.longitude
                customLocationLabel = item.name ?? trimmed
            } else {
                placeSearchError = "No matching place found for \"\(trimmed)\"."
            }
        } catch {
            placeSearchError = "Could not find \"\(trimmed)\". Check your connection or adjust coordinates."
        }

        isSearchingPlace = false
    }

    func resetFilters(now: Date = Date()) {
        endDate = now
        startDate = Calendar.current.date(byAdding: .day, value: -7, to: now) ?? now.addingTimeInterval(-7 * 86_400)
        minMagnitude = 2.5
        maxMagnitude = 9.5
        useDepthFilter = false
        minDepthKm = 0
        maxDepthKm = 300
        radiusOriginMode = .anywhere
        maxRadiusKm = 500
        sortOption = .newest
        results = []
        totalMatchingCount = nil
        requiresLargeQueryConfirmation = false
        hasSearched = false
        error = nil
    }

    private func applyClientSorting(_ features: [Feature], userCoordinate: CLLocationCoordinate2D?) -> [Feature] {
        let referenceCoordinate: CLLocationCoordinate2D? = switch radiusOriginMode {
        case .customPoint:
            CLLocationCoordinate2D(latitude: customLatitude, longitude: customLongitude)
        case .currentLocation, .anywhere:
            userCoordinate
        }

        switch sortOption {
        case .closest:
            guard let ref = referenceCoordinate else { return features }
            return features.sorted { lhs, rhs in
                let d1 = GeoDistance.kilometers(from: ref, to: lhs) ?? .greatestFiniteMagnitude
                let d2 = GeoDistance.kilometers(from: ref, to: rhs) ?? .greatestFiniteMagnitude
                return d1 < d2
            }
        case .newest:
            return features.sorted { ($0.properties.time ?? 0) > ($1.properties.time ?? 0) }
        case .oldest:
            return features.sorted { ($0.properties.time ?? 0) < ($1.properties.time ?? 0) }
        case .largestMagnitude:
            return features.sorted { ($0.magnitude ?? -10) > ($1.magnitude ?? -10) }
        case .smallestMagnitude:
            return features.sorted { ($0.magnitude ?? 100) < ($1.magnitude ?? 100) }
        }
    }
}
