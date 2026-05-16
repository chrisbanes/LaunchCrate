import SwiftUI

struct ServicesWindowView: View {
    @Bindable var model: AppModel
    // TODO(Task 9): Inject listModel from AppModel for live refresh instead of hardcoded preview data.
    @State private var listModel = ServicesListViewModel(records: [sampleRecord(label: "com.example.backup")])

    var body: some View {
        NavigationSplitView {
            SidebarView(selection: $model.sidebarSelection)
        } content: {
            ServicesTableView(model: listModel)
        } detail: {
            if let record = listModel.visibleRecords.first {
                ServiceInspectorView(model: ServiceInspectorViewModel(record: record))
            } else {
                ContentUnavailableView("No service selected", systemImage: "rectangle.on.rectangle")
            }
        }
        .onChange(of: model.sidebarSelection) { _, newValue in
            listModel.sidebarSelection = newValue
        }
        .frame(minWidth: 1200, minHeight: 720)
    }
}
