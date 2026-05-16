import SwiftUI

@main
struct LaunchCrateApp: App {
    @State private var model = AppModel.production()

    var body: some Scene {
        WindowGroup {
            ServicesWindowView(model: model)
        }
    }
}
