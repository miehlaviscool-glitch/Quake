import SwiftUI

@main
struct QuakeApp: App {
    @State private var navigationModel = AppNavigationModel()

    var body: some Scene {
        WindowGroup {
            ContentView(navigationModel: navigationModel)
        }
    }
}
