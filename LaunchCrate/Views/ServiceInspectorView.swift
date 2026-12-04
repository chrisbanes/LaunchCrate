import SwiftUI

struct ServiceInspectorView: View {
    @Bindable var model: ServiceInspectorViewModel
    let onEdit: () -> Void
    let onDelete: () -> Void
    let onAction: (ServiceInspectorViewModel.Action) -> Void
    @State private var confirmingDelete = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(model.record.label).font(.title2.weight(.semibold))
            if let warningBanner = model.warningBanner {
                Text(warningBanner).foregroundStyle(.orange)
            }
            if let failure = model.actionFailure {
                ActionFailureBanner(failure: failure, onDismiss: model.clearActionFailure)
            }
            if let fileActionError = model.fileActionError {
                Text(fileActionError).foregroundStyle(.red)
            }
            if model.record.lintError != nil {
                Button("Reveal in Finder") { model.revealInFinder() }
            }
            HStack {
                Button("Enable") { onAction(.enable) }
                Button("Disable") { onAction(.disable) }
                Button("Start") { onAction(.start) }
                Button("Stop") { onAction(.stop) }
                Button("Restart") { onAction(.restart) }
                Spacer()
                Button("Edit…", action: onEdit)
                    .disabled(!model.record.canEdit)
                Button("Delete…", role: .destructive) { confirmingDelete = true }
                    .disabled(!model.canDelete)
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
                    ServiceStateLabel(record: model.record)
                    Text(model.record.diagnostics.summary)
                    Text(model.record.plistPath).font(.system(.body, design: .monospaced))
                }
            }
            Spacer()
        }
        .padding(24)
    }
}

/// Inline action failure: a plain-language summary, with the launchctl command, exit code and stderr under Details.
private struct ActionFailureBanner: View {
    let failure: ActionFailure
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red)
                Text(failure.summary)
                Spacer()
                Button("Dismiss", action: onDismiss)
            }
            if let details = failure.details {
                DisclosureGroup("Details") {
                    Grid(alignment: .leadingFirstTextBaseline, verticalSpacing: 4) {
                        GridRow {
                            Text("Command").foregroundStyle(.secondary)
                            Text(details.command)
                        }
                        GridRow {
                            Text("Exit code").foregroundStyle(.secondary)
                            Text(String(details.exitCode))
                        }
                        GridRow {
                            Text("stderr").foregroundStyle(.secondary)
                            Text(details.stderr.trimmingCharacters(in: .whitespacesAndNewlines))
                        }
                    }
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .padding(10)
        .background(.red.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
    }
}
