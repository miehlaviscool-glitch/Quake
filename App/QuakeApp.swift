import SwiftData
import SwiftUI

@main
struct QuakeApp: App {
    private let client: USGSClientProtocol
    private let modelContainer: ModelContainer
    @State private var navigationModel = AppNavigationModel()
    @State private var settings: AppSettings
    @State private var feedViewModel: FeedViewModel
    @State private var mapViewModel = QuakeMapViewModel()
    @State private var locationService = LocationService()

    init() {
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
                client: client
            )
            .modelContainer(modelContainer)
        }
    }
}
