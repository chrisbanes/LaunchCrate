import SwiftUI

struct ServicesTableView: View {
    @Bindable var model: ServicesListViewModel

    var body: some View {
        Table(model.visibleRecords) {
            TableColumn("Label", value: \.label)
            TableColumn("Path") { Text($0.plistPath).font(.system(.body, design: .monospaced)) }
        }
        .searchable(text: $model.searchText)
    }
}
