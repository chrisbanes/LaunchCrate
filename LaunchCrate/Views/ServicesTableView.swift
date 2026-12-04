import SwiftUI

struct ServicesTableView: View {
    @Bindable var model: ServicesListViewModel
    var onSelect: (LaunchServiceRecord) -> Void

    @State private var selectedID: LaunchServiceRecord.ID?

    var body: some View {
        Table(model.visibleRecords, selection: $selectedID) {
            TableColumn("Label", value: \.label)
            TableColumn("State") { record in
                if record.lintError != nil { Text("Malformed") } else { ServiceStateLabel(runtime: record.runtime) }
            }
            TableColumn("Path") { Text($0.plistPath).font(.system(.body, design: .monospaced)) }
        }
        .searchable(text: $model.searchText)
        .onChange(of: selectedID) { _, id in
            guard let id, let record = model.visibleRecords.first(where: { $0.id == id }) else { return }
            onSelect(record)
        }
    }
}

/// Runtime status title plus a "Disabled" badge; shared by the table and the inspector.
struct ServiceStateLabel: View {
    let runtime: ServiceRuntimeState

    var body: some View {
        HStack(spacing: 6) {
            Text(runtime.statusTitle)
            if runtime.isDisabled {
                Text("Disabled")
                    .font(.caption)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(.secondary.opacity(0.2), in: Capsule())
            }
        }
    }
}
