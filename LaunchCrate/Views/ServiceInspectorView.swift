import SwiftUI

struct ServiceInspectorView: View {
    @Bindable var model: ServiceInspectorViewModel
    let onEdit: () -> Void
    let onDelete: () -> Void
    @State private var actionError: String?
    @State private var confirmingDelete = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(model.record.label).font(.title2.weight(.semibold))
            if let warningBanner = model.warningBanner {
                Text(warningBanner).foregroundStyle(.orange)
            }
            if let actionError {
                Text(actionError).foregroundStyle(.red)
            }
            if let fileActionError = model.fileActionError {
                Text(fileActionError).foregroundStyle(.red)
            }
            if model.record.lintError != nil {
                Button("Reveal in Finder") { model.revealInFinder() }
            }
            HStack {
                Button("Enable") { perform(.enable) }
                Button("Disable") { perform(.disable) }
                Button("Start") { perform(.start) }
                Button("Stop") { perform(.stop) }
                Button("Restart") { perform(.restart) }
                Spacer()
                Button("Edit…", action: onEdit)
                    .disabled(!model.record.canEdit)
                Button("Delete…", role: .destructive) { confirmingDelete = true }
                    .disabled(!model.record.canEdit)
            }
            .confirmationDialog("Delete \(model.record.label)?", isPresented: $confirmingDelete) {
                Button("Move to Trash", role: .destructive, action: onDelete)
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(model.deleteConfirmationMessage)
            }
            Picker("Tab", selection: $model.selectedTab) {
                Text("Overview").tag(ServiceInspectorViewModel.Tab.overview)
                Text("Diagnostics").tag(ServiceInspectorViewModel.Tab.diagnostics)
            }
            .pickerStyle(.segmented)

            if model.selectedTab == .diagnostics {
                DiagnosticsPanelView(record: model.record) { model.openLog($0) }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    ServiceStateLabel(runtime: model.record.runtime)
                    Text(model.record.diagnostics.summary)
                    Text(model.record.plistPath).font(.system(.body, design: .monospaced))
                }
            }
            Spacer()
        }
        .padding(24)
    }

    private func perform(_ action: ServiceInspectorViewModel.Action) {
        do {
            try model.perform(action)
            actionError = nil
        } catch {
            actionError = error.localizedDescription
        }
    }
}
