import SwiftUI

struct SidebarView: View {
    @Binding var selection: AppModel.SidebarSelection

    var body: some View {
        List(selection: $selection) {
            Text("All Services").tag(AppModel.SidebarSelection.allServices)
            Text("User Agents").tag(AppModel.SidebarSelection.userAgents)
            Text("Local Agents").tag(AppModel.SidebarSelection.localAgents)
            Text("System Daemons").tag(AppModel.SidebarSelection.systemDaemons)
            Text("Failed").tag(AppModel.SidebarSelection.failed)
            Text("Preferences").tag(AppModel.SidebarSelection.preferences)
        }
        .navigationTitle("LaunchCrate")
    }
}
