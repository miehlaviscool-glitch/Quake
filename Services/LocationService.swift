import CoreLocation
import Foundation
import Observation

/// Manages "When In Use" user location permission and provides a graceful fallback when denied or unavailable.
@MainActor
@Observable
final class LocationService: NSObject {
    var authorizationStatus: CLAuthorizationStatus
    var currentCoordinate: CLLocationCoordinate2D?
    var isUpdatingLocation = false
    var lastErrorMessage: String?

    private let manager: CLLocationManager

    override init() {
        let locationManager = CLLocationManager()
        self.manager = locationManager
        self.authorizationStatus = locationManager.authorizationStatus
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    var isAuthorized: Bool {
        authorizationStatus == .authorizedWhenInUse || authorizationStatus == .authorizedAlways
    }

    var isDeniedOrRestricted: Bool {
        authorizationStatus == .denied || authorizationStatus == .restricted
    }

    var statusDescription: String {
        switch authorizationStatus {
        case .notDetermined:
            return "Location not requested"
        case .restricted:
            return "Location restricted"
        case .denied:
            return "Location permission denied"
        case .authorizedWhenInUse, .authorizedAlways:
            return currentCoordinate == nil ? "Locating…" : "Location active"
        @unknown default:
            return "Location unavailable"
        }
    }

    func requestPermissionAndUpdate() {
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            requestOneTimeLocation()
        case .denied, .restricted:
            isUpdatingLocation = false
            lastErrorMessage = "Location access is off. You can enable it in iOS Settings."
        @unknown default:
            break
        }
    }

    func requestOneTimeLocation() {
        guard isAuthorized else { return }
        isUpdatingLocation = true
        lastErrorMessage = nil
        manager.requestLocation()
    }

    func distanceKm(to quake: Feature) -> Double? {
        GeoDistance.kilometers(from: currentCoordinate, to: quake)
    }
}

extension LocationService: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.authorizationStatus = status
            if self.isAuthorized {
                self.requestOneTimeLocation()
            } else {
                self.isUpdatingLocation = false
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let coordinate = locations.last?.coordinate else { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.currentCoordinate = coordinate
            self.isUpdatingLocation = false
            self.lastErrorMessage = nil
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        let message = error.localizedDescription
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.isUpdatingLocation = false
            self.lastErrorMessage = message
        }
    }
}
