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
                ServicesTableView(model: model.listViewModel) { record in
                    model.selectRecord(record)
                }
            }
        } detail: {
            if let inspectorModel = model.inspectorViewModel {
                ServiceInspectorView(model: inspectorModel)
            } else {
                Text("Select a service")
            }
        }
        .task {
            do {
                try await model.refresh()
            } catch {
                model.errorMessage = error.localizedDescription
            }
            if preferencesModel == nil {
                preferencesModel = PreferencesViewModel(store: model.preferencesStore)
            }
        }
        .onChange(of: model.sidebarSelection) { _, newValue in
            model.listViewModel.sidebarSelection = newValue
        }
        .overlay(alignment: .top) {
            if let message = model.errorMessage {
                HStack {
                    Text(message).foregroundStyle(.white)
                    Spacer()
                    Button("Dismiss") { model.errorMessage = nil }
                        .foregroundStyle(.white)
                }
                .padding(10)
                .background(.red.opacity(0.85))
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeInOut, value: model.errorMessage != nil)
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
                do {
                    try model.repository.saveUserService(document: document)
                    showingCreateSheet = false
                    Task {
                        do {
                            try await model.refresh()
                        } catch {
                            model.errorMessage = error.localizedDescription
                        }
                    }
                } catch {
                    model.errorMessage = error.localizedDescription
                }
            }
            .frame(minWidth: 960, minHeight: 640)
        }
        .frame(minWidth: 1200, minHeight: 720)
    }
}
