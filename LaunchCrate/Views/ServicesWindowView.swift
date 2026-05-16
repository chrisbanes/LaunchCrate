import SwiftUI

struct ServicesWindowView: View {
    @Bindable var model: AppModel
    @State private var listModel = ServicesListViewModel(records: [sampleRecord(label: "com.example.backup")])

    var body: some View {
        NavigationSplitView {
            SidebarView(selection: $model.sidebarSelection)
        } content: {
            ServicesTableView(model: listModel)
        } detail: {
            ServiceInspectorView(model: ServiceInspectorViewModel(record: listModel.visibleRecords.first!))
        }
        .frame(minWidth: 1200, minHeight: 720)
    }
}
