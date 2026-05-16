import SwiftUI

struct ServicesWindowView: View {
    @Bindable var model: AppModel
    @State private var preferencesModel = PreferencesViewModel(store: PreferencesStore())
    @State private var showingCreateSheet = false

    var body: some View {
        NavigationSplitView {
            SidebarView(selection: $model.sidebarSelection)
        } content: {
            if model.sidebarSelection == .preferences {
                PreferencesView(model: preferencesModel)
            } else {
                ServicesTableView(model: model.listViewModel)
            }
        } detail: {
            if let record = model.selectedRecord {
                ServiceInspectorView(model: ServiceInspectorViewModel(record: record, launchctl: model.repository.launchctl))
            } else {
                Text("Select a service")
            }
        }
        .task { try? await model.refresh() }
        .onChange(of: model.sidebarSelection) { _, newValue in
            model.listViewModel.sidebarSelection = newValue
        }
        .toolbar {
            ToolbarItem {
                Button {
                    showingCreateSheet = true
                } label: {
                    Label("Create Service", systemImage: "plus")
                }
            }
        }
        .sheet(isPresented: $showingCreateSheet) {
            CreateServiceView { document in
                try? model.repository.saveUserAgent(document: document)
                showingCreateSheet = false
                Task { try? await model.refresh() }
            }
            .frame(minWidth: 960, minHeight: 640)
        }
        .frame(minWidth: 1200, minHeight: 720)
    }
}
