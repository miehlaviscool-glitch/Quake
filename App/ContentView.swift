import SwiftUI

struct ContentView: View {
    @Bindable var navigationModel: AppNavigationModel
    @Bindable var feedViewModel: FeedViewModel

    var body: some View {
        TabView(selection: $navigationModel.selectedTab) {
            FeedView(viewModel: feedViewModel)
                .tabItem {
                    Label(AppTab.feed.title, systemImage: AppTab.feed.systemImage)
                }
                .tag(AppTab.feed)
                .accessibilityLabel(AppTab.feed.accessibilityLabel)

            ForEach(AppTab.allCases.filter { $0 != .feed }) { tab in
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
        feedViewModel: FeedViewModel()
    )
}
