import SwiftUI

struct ServicesWindowView: View {
    @Bindable var model: AppModel
    @State private var preferencesModel: PreferencesViewModel?
    @State private var showingCreateSheet = false
    @State private var editingRecord: LaunchServiceRecord?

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
                let record = inspectorModel.record
                ServiceInspectorView(
                    model: inspectorModel,
                    onEdit: { editingRecord = record },
                    onDelete: { delete(record) },
                    onAction: { action in Task { await model.perform(action) } }
                )
            } else {
                Text("Select a service")
            }
        }
        .task {
            await model.refreshReportingErrors()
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
            CreateServiceView(onCreate: create, onCancel: { showingCreateSheet = false })
                .frame(minWidth: 960, minHeight: 640)
        }
        .sheet(item: $editingRecord) { record in
            EditServiceView(record: record, onSave: { save(record, $0) }, onCancel: { editingRecord = nil })
                .frame(minWidth: 960, minHeight: 640)
        }
        .frame(minWidth: 1200, minHeight: 720)
    }

    private func create(_ document: LaunchdPlistDocument) {
        Task {
            do {
                try await model.createService(document)
                showingCreateSheet = false
            } catch {
                // AppModel already reported the failure. Keep the input unless the plist was written; then a retry would hit fileExists.
                if error is PlistWrittenError { showingCreateSheet = false }
            }
        }
    }

    private func save(_ record: LaunchServiceRecord, _ document: LaunchdPlistDocument) {
        Task {
            do {
                try await model.saveService(record, document: document)
                editingRecord = nil
            } catch {
                // AppModel already reported the failure. Keep the edits unless they reached disk.
                if error is PlistWrittenError { editingRecord = nil }
            }
        }
    }

    private func delete(_ record: LaunchServiceRecord) {
        Task {
            // AppModel refreshes and reports any failure itself.
            try? await model.deleteService(record)
        }
    }
}
