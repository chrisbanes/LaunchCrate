import SwiftUI

struct ServicesWindowView: View {
    @Bindable var model: AppModel

    var body: some View {
        NavigationSplitView {
            Text("LaunchCrate")
        } detail: {
            Text("Services")
        }
        .frame(minWidth: 980, minHeight: 640)
    }
}
