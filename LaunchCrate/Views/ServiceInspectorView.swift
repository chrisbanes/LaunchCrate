import SwiftUI

struct ServiceInspectorView: View {
    @Bindable var model: ServiceInspectorViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(model.record.label).font(.title2.weight(.semibold))
            if let warningBanner = model.warningBanner {
                Text(warningBanner).foregroundStyle(.orange)
            }
            HStack {
                Button("Enable") { try? model.perform(.enable) }
                Button("Disable") { try? model.perform(.disable) }
                Button("Start") { try? model.perform(.start) }
                Button("Stop") { try? model.perform(.stop) }
                Button("Restart") { try? model.perform(.restart) }
            }
            Picker("Tab", selection: $model.selectedTab) {
                Text("Overview").tag(ServiceInspectorViewModel.Tab.overview)
                Text("Diagnostics").tag(ServiceInspectorViewModel.Tab.diagnostics)
            }
            .pickerStyle(.segmented)

            if model.selectedTab == .diagnostics {
                DiagnosticsPanelView(record: model.record)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Text(model.record.diagnostics.summary)
                    Text(model.record.plistPath).font(.system(.body, design: .monospaced))
                }
            }
            Spacer()
        }
        .padding(24)
    }
}
