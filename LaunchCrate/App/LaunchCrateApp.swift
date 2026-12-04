import AppKit
import SwiftUI

@main
enum LaunchCrateEntry {
    static func main() {
        // Under XCTest the host app must stay invisible, unfocused and away from real launchd.
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
            NSApplication.shared.setActivationPolicy(.prohibited)
            TestHostApp.main()
        } else {
            LaunchCrateApp.main()
        }
    }
}

private struct TestHostApp: App {
    var body: some Scene {
        Settings { EmptyView() }
    }
}

struct LaunchCrateApp: App {
    @State private var model = AppModel.production()

    var body: some Scene {
        WindowGroup {
            ServicesWindowView(model: model)
        }
        .commands {
            CommandGroup(after: .toolbar) {
                Button("Refresh") { Task { await model.refreshReportingErrors() } }
                    .keyboardShortcut("r")
            }
        }
    }
}
