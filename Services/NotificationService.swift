import Foundation
import Observation
import UserNotifications

struct LocalNotificationPayload: Equatable, Sendable {
    let identifier: String
    let title: String
    let subtitle: String
    let body: String
    let eventID: String
}

/// Protocol over `UNUserNotificationCenter` so alert delivery can be unit-tested deterministically.
protocol LocalNotificationDelivering: Sendable {
    func authorizationStatus() async -> UNAuthorizationStatus
    func requestAuthorization() async throws -> Bool
    func deliver(_ payload: LocalNotificationPayload) async throws
}

final class UserNotificationDeliverer: LocalNotificationDelivering, Sendable {
    func authorizationStatus() async -> UNAuthorizationStatus {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        return settings.authorizationStatus
    }

    func requestAuthorization() async throws -> Bool {
        try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
    }

    func deliver(_ payload: LocalNotificationPayload) async throws {
        let content = UNMutableNotificationContent()
        content.title = payload.title
        content.subtitle = payload.subtitle
        content.body = payload.body
        content.sound = .default
        content.userInfo = ["eventID": payload.eventID]

        let request = UNNotificationRequest(
            identifier: payload.identifier,
            content: content,
            trigger: nil
        )
        try await UNUserNotificationCenter.current().add(request)
    }
}

@MainActor
@Observable
final class NotificationService {
    var authorizationStatus: UNAuthorizationStatus = .notDetermined
    var lastCheckDate: Date?
    var lastCheckStatusMessage: String?

    private let deliverer: LocalNotificationDelivering
    private let eventStore: NotifiedEventStore

    init(
        deliverer: LocalNotificationDelivering = UserNotificationDeliverer(),
        eventStore: NotifiedEventStore = NotifiedEventStore()
    ) {
        self.deliverer = deliverer
        self.eventStore = eventStore
    }

    var isAuthorized: Bool {
        authorizationStatus == .authorized || authorizationStatus == .provisional
    }

    var authorizationLabel: String {
        switch authorizationStatus {
        case .authorized: return "Allowed"
        case .provisional: return "Provisional"
        case .denied: return "Denied (enable in iOS Settings)"
        case .notDetermined: return "Not Requested"
        case .ephemeral: return "Ephemeral"
        @unknown default: return "Unknown"
        }
    }

    func refreshAuthorizationStatus() async {
        authorizationStatus = await deliverer.authorizationStatus()
    }

    @discardableResult
    func requestAuthorization() async -> Bool {
        do {
            let granted = try await deliverer.requestAuthorization()
            await refreshAuthorizationStatus()
            return granted
        } catch {
            await refreshAuthorizationStatus()
            return false
        }
    }

    /// Checks the USGS feed for new quakes matching any alert-enabled saved location and posts
    /// de-duplicated local notifications. Returns the number of newly posted notifications.
    @discardableResult
    func checkAndDeliverAlerts(
        client: USGSClientProtocol,
        savedLocations: [SavedLocationSnapshot],
        minMagnitude: Double,
        defaultRadiusKm: Double,
        unit: DistanceUnit = .kilometers,
        now: Date = Date()
    ) async -> Int {
        let activeLocations = savedLocations.filter(\.alertEnabled)
        guard !activeLocations.isEmpty else {
            lastCheckDate = now
            lastCheckStatusMessage = "Add at least one saved location with alerts enabled."
            return 0
        }

        let feedLevel: FeedMagnitudeLevel
        if minMagnitude >= 4.5 {
            feedLevel = .m4_5
        } else if minMagnitude >= 2.5 {
            feedLevel = .m2_5
        } else {
            feedLevel = .all
        }

        do {
            let collection = try await client.fetchSummary(
                level: feedLevel,
                period: .day,
                forceRefresh: true
            )
            let candidates = QuakeAlertEvaluator.evaluate(
                features: collection.features,
                savedLocations: activeLocations,
                minMagnitude: minMagnitude,
                defaultRadiusKm: defaultRadiusKm,
                alreadyNotifiedIDs: eventStore.notifiedIDs(),
                now: now
            )

            var deliveredIDs: [String] = []
            for candidate in candidates.prefix(5) {
                let payload = Self.makePayload(for: candidate, unit: unit)
                try await deliverer.deliver(payload)
                deliveredIDs.append(candidate.quake.id)
            }

            eventStore.markNotified(deliveredIDs)
            lastCheckDate = now
            if deliveredIDs.isEmpty {
                lastCheckStatusMessage = "Checked USGS feed — no new matching earthquakes."
            } else {
                lastCheckStatusMessage = "Sent \(deliveredIDs.count) new earthquake \(deliveredIDs.count == 1 ? "alert" : "alerts")."
            }
            return deliveredIDs.count
        } catch {
            lastCheckDate = now
            lastCheckStatusMessage = APIError.map(error).errorDescription
            return 0
        }
    }

    func sendTestNotification() async -> Bool {
        let payload = LocalNotificationPayload(
            identifier: "quake-test-\(UUID().uuidString)",
            title: "Quake Alerts Active",
            subtitle: "Test Notification",
            body: "Local notifications are working. Quake will alert you when nearby earthquakes exceed your threshold.",
            eventID: "test"
        )
        do {
            try await deliverer.deliver(payload)
            return true
        } catch {
            return false
        }
    }

    static func makePayload(for candidate: QuakeAlertCandidate, unit: DistanceUnit) -> LocalNotificationPayload {
        let quake = candidate.quake
        let distanceText = QuakeFormatters.distance(candidate.distanceKm, unit: unit) ?? ""
        let depthText = QuakeFormatters.depthShort(quake.depthKm, unit: unit)

        var bodyParts: [String] = [quake.displayPlace]
        if !distanceText.isEmpty {
            bodyParts.append(distanceText)
        }
        bodyParts.append("Depth \(depthText)")
        if quake.isTsunamiWarning {
            bodyParts.append("Tsunami advisory flagged")
        }

        return LocalNotificationPayload(
            identifier: "quake-\(quake.id)",
            title: "M \(quake.formattedMagnitude) Earthquake near \(candidate.matchedLocation.name)",
            subtitle: quake.severity.label,
            body: bodyParts.joined(separator: " · "),
            eventID: quake.id
        )
    }
}
