import SwiftData
import SwiftUI

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Bindable var navigationModel: AppNavigationModel
    @Bindable var settings: AppSettings
    @Bindable var feedViewModel: FeedViewModel
    @Bindable var mapViewModel: QuakeMapViewModel
    @Bindable var locationService: LocationService
    @Bindable var notificationService: NotificationService
    let client: USGSClientProtocol

    init(
        navigationModel: AppNavigationModel,
        settings: AppSettings,
        feedViewModel: FeedViewModel,
        mapViewModel: QuakeMapViewModel,
        locationService: LocationService,
        notificationService: NotificationService,
        client: USGSClientProtocol = USGSClient()
    ) {
        self.navigationModel = navigationModel
        self.settings = settings
        self.feedViewModel = feedViewModel
        self.mapViewModel = mapViewModel
        self.locationService = locationService
        self.notificationService = notificationService
        self.client = client
    }

    var body: some View {
        TabView(selection: $navigationModel.selectedTab) {
            FeedView(
                viewModel: feedViewModel,
                locationService: locationService,
                client: client,
                unit: settings.distanceUnit
            )
            .tabItem {
                Label(AppTab.feed.title, systemImage: AppTab.feed.systemImage)
            }
            .tag(AppTab.feed)
            .accessibilityLabel(AppTab.feed.accessibilityLabel)

            QuakeMapView(
                feedViewModel: feedViewModel,
                mapViewModel: mapViewModel,
                locationService: locationService,
                client: client,
                unit: settings.distanceUnit
            )
            .tabItem {
                Label(AppTab.map.title, systemImage: AppTab.map.systemImage)
            }
            .tag(AppTab.map)
            .accessibilityLabel(AppTab.map.accessibilityLabel)

            StatsView(
                feedViewModel: feedViewModel,
                unit: settings.distanceUnit
            )
            .tabItem {
                Label(AppTab.stats.title, systemImage: AppTab.stats.systemImage)
            }
            .tag(AppTab.stats)
            .accessibilityLabel(AppTab.stats.accessibilityLabel)

            SavedLocationsView(
                feedViewModel: feedViewModel,
                locationService: locationService,
                client: client,
                unit: settings.distanceUnit
            )
            .tabItem {
                Label(AppTab.saved.title, systemImage: AppTab.saved.systemImage)
            }
            .tag(AppTab.saved)
            .accessibilityLabel(AppTab.saved.accessibilityLabel)

            SettingsView(
                settings: settings,
                feedViewModel: feedViewModel,
                notificationService: notificationService,
                client: client
            )
            .tabItem {
                Label(AppTab.settings.title, systemImage: AppTab.settings.systemImage)
            }
            .tag(AppTab.settings)
            .accessibilityLabel(AppTab.settings.accessibilityLabel)
        }
        .preferredColorScheme(settings.theme.colorScheme)
        .onChange(of: feedViewModel.quakes) { _, newQuakes in
            guard !newQuakes.isEmpty else { return }
            QuakeModelContainer.cacheFeatures(newQuakes, in: modelContext)
            WidgetSnapshotBuilder.syncToWidget(
                features: newQuakes,
                referenceCoordinate: locationService.currentCoordinate,
                unit: settings.distanceUnit
            )
        }
        .onChange(of: settings.distanceUnit) { _, newUnit in
            guard !feedViewModel.quakes.isEmpty else { return }
            WidgetSnapshotBuilder.syncToWidget(
                features: feedViewModel.quakes,
                referenceCoordinate: locationService.currentCoordinate,
                unit: newUnit
            )
        }
    }
}
