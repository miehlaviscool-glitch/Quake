import SwiftUI

@main
struct QuakeApp: App {
    private let client: USGSClientProtocol
    @State private var navigationModel = AppNavigationModel()
    @State private var feedViewModel: FeedViewModel
    @State private var mapViewModel = QuakeMapViewModel()

    init() {
        let sharedClient = USGSClient()
        self.client = sharedClient
        _feedViewModel = State(initialValue: FeedViewModel(client: sharedClient))
    }

    var body: some Scene {
        WindowGroup {
            ContentView(
                navigationModel: navigationModel,
                feedViewModel: feedViewModel,
                mapViewModel: mapViewModel,
                client: client
            )
        }
    }
}
