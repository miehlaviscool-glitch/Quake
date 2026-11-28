import SwiftUI

@main
struct QuakeApp: App {
    @State private var navigationModel = AppNavigationModel()
    @State private var feedViewModel = FeedViewModel(client: USGSClient())

    var body: some Scene {
        WindowGroup {
            ContentView(
                navigationModel: navigationModel,
                feedViewModel: feedViewModel
            )
        }
    }
}
