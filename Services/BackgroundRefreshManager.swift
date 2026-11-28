import BackgroundTasks
import Foundation

/// Registers and schedules `BGAppRefreshTask` (`com.miehlav.quake.refresh`) to check USGS feeds
/// in the background and deliver local notifications near saved locations.
final class BackgroundRefreshManager: @unchecked Sendable {
    static let shared = BackgroundRefreshManager()

    private let lock = NSLock()
    private var isRegistered = false

    private init() {}

    var taskIdentifier: String {
        AppIdentifiers.current.backgroundRefreshTaskID
    }

    func registerTask() {
        lock.lock()
        guard !isRegistered else {
            lock.unlock()
            return
        }
        isRegistered = true
        lock.unlock()

        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: taskIdentifier,
            using: nil
        ) { [weak self] task in
            guard let refreshTask = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            self?.handleAppRefresh(task: refreshTask)
        }
    }

    func scheduleNextRefresh(minimumDelay: TimeInterval = 15 * 60) {
        let request = BGAppRefreshTaskRequest(identifier: taskIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: minimumDelay)
        try? BGTaskScheduler.shared.submit(request)
    }

    func cancelPendingRefresh() {
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: taskIdentifier)
    }

    private func handleAppRefresh(task: BGAppRefreshTask) {
        let worker = Task { @MainActor in
            let settings = AppSettings()
            guard settings.notificationsEnabled else {
                task.setTaskCompleted(success: true)
                return
            }

            // Reschedule the next periodic check before running work.
            self.scheduleNextRefresh()

            let savedLocations = SharedPreferencesStore().loadLocationSnapshots()
            let notificationService = NotificationService()
            let client = USGSClient()

            _ = await notificationService.checkAndDeliverAlerts(
                client: client,
                savedLocations: savedLocations,
                minMagnitude: settings.notificationMagnitudeThreshold,
                defaultRadiusKm: settings.notificationRadiusKm,
                unit: settings.distanceUnit
            )
            task.setTaskCompleted(success: true)
        }

        task.expirationHandler = {
            worker.cancel()
            task.setTaskCompleted(success: false)
        }
    }
}
