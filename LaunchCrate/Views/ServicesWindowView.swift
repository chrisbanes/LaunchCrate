import SwiftUI

struct ServicesWindowView: View {
    @Bindable var model: AppModel
    @State private var preferencesModel: PreferencesViewModel?
    @State private var showingCreateSheet = false

    var body: some View {
        NavigationSplitView {
            SidebarView(selection: $model.sidebarSelection)
        } content: {
            if model.sidebarSelection == .preferences {
                if let prefsModel = preferencesModel {
                    PreferencesView(model: prefsModel)
                }
            } else {
                ServicesTableView(model: model.listViewModel)
            }
        } detail: {
            if let inspectorModel = model.inspectorViewModel {
                ServiceInspectorView(model: inspectorModel)
            } else {
                Text("Select a service")
            }
        }
        .task {
            try? await model.refresh()
            if preferencesModel == nil {
                preferencesModel = PreferencesViewModel(store: model.preferencesStore)
            }
        }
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
