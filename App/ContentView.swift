import SwiftUI

struct ContentView: View {
    @Bindable var navigationModel: AppNavigationModel
    @Bindable var feedViewModel: FeedViewModel
    @Bindable var mapViewModel: QuakeMapViewModel
    @Bindable var locationService: LocationService
    let client: USGSClientProtocol

    init(
        navigationModel: AppNavigationModel,
        feedViewModel: FeedViewModel,
        mapViewModel: QuakeMapViewModel,
        locationService: LocationService,
        client: USGSClientProtocol = USGSClient()
    ) {
        self.navigationModel = navigationModel
        self.feedViewModel = feedViewModel
        self.mapViewModel = mapViewModel
        self.locationService = locationService
        self.client = client
    }

    var body: some View {
        TabView(selection: $navigationModel.selectedTab) {
            FeedView(
                viewModel: feedViewModel,
                locationService: locationService,
                client: client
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
                client: client
            )
            .tabItem {
                Label(AppTab.map.title, systemImage: AppTab.map.systemImage)
            }
            .tag(AppTab.map)
            .accessibilityLabel(AppTab.map.accessibilityLabel)

            StatsView(feedViewModel: feedViewModel)
                .tabItem {
                    Label(AppTab.stats.title, systemImage: AppTab.stats.systemImage)
                }
                .tag(AppTab.stats)
                .accessibilityLabel(AppTab.stats.accessibilityLabel)

            ForEach(AppTab.allCases.filter { $0 == .saved || $0 == .settings }) { tab in
                PlaceholderTabView(tab: tab)
                    .tabItem {
                        Label(tab.title, systemImage: tab.systemImage)
                    }
                    .tag(tab)
                    .accessibilityLabel(tab.accessibilityLabel)
            }
        }
    }
}

#Preview {
    ContentView(
        navigationModel: AppNavigationModel(),
        feedViewModel: FeedViewModel(),
        mapViewModel: QuakeMapViewModel(),
        locationService: LocationService()
    )
}
