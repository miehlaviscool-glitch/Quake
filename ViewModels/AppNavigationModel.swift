import Observation

@Observable
final class AppNavigationModel {
    var selectedTab: AppTab

    init(selectedTab: AppTab = .feed) {
        self.selectedTab = selectedTab
    }

    func select(_ tab: AppTab) {
        selectedTab = tab
    }
}
