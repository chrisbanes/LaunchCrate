import SwiftUI

@main
struct LaunchCrateApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            ServicesWindowView(model: model)
        }
    }
}
