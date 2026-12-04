import SwiftUI

struct ServicesTableView: View {
    @Bindable var model: ServicesListViewModel
    var onSelect: (LaunchServiceRecord) -> Void

    @State private var selectedID: LaunchServiceRecord.ID?

    var body: some View {
        Table(model.visibleRecords, selection: $selectedID) {
            TableColumn("Label", value: \.label)
            TableColumn("Path") { Text($0.plistPath).font(.system(.body, design: .monospaced)) }
        }
        .searchable(text: $model.searchText)
        .onChange(of: selectedID) { _, id in
            guard let id, let record = model.visibleRecords.first(where: { $0.id == id }) else { return }
            onSelect(record)
        }
    }
}
