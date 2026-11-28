import SwiftUI

struct ContentView: View {
    @Bindable var navigationModel: AppNavigationModel

    var body: some View {
        TabView(selection: $navigationModel.selectedTab) {
            ForEach(AppTab.allCases) { tab in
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
    ContentView(navigationModel: AppNavigationModel())
}
