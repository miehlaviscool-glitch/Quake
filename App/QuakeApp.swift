import SwiftData
import SwiftUI

@main
struct QuakeApp: App {
    @Environment(\.scenePhase) private var scenePhase

    private let client: USGSClientProtocol
    private let modelContainer: ModelContainer
    @State private var navigationModel = AppNavigationModel()
    @State private var settings: AppSettings
    @State private var feedViewModel: FeedViewModel
    @State private var mapViewModel = QuakeMapViewModel()
    @State private var locationService = LocationService()
    @State private var notificationService = NotificationService()

    init() {
        BackgroundRefreshManager.shared.registerTask()
        let sharedClient = USGSClient()
        let appSettings = AppSettings()
        self.client = sharedClient
        self.modelContainer = QuakeModelContainer.makeContainer()
        _settings = State(initialValue: appSettings)
        _feedViewModel = State(
            initialValue: FeedViewModel(
                client: sharedClient,
                defaultPeriod: .day,
                defaultLevel: appSettings.defaultMagnitudeLevel
            )
        )
    }

    var body: some Scene {
        WindowGroup {
            ContentView(
                navigationModel: navigationModel,
                settings: settings,
                feedViewModel: feedViewModel,
                mapViewModel: mapViewModel,
                locationService: locationService,
                notificationService: notificationService,
                client: client
            )
            .modelContainer(modelContainer)
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .background && settings.notificationsEnabled {
                BackgroundRefreshManager.shared.scheduleNextRefresh()
            }
        }
    }
}
