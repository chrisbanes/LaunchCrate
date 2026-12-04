import SwiftUI

struct ServiceInspectorView: View {
    @Bindable var model: ServiceInspectorViewModel
    @State private var actionError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(model.record.label).font(.title2.weight(.semibold))
            if let warningBanner = model.warningBanner {
                Text(warningBanner).foregroundStyle(.orange)
            }
            if let actionError {
                Text(actionError).foregroundStyle(.red)
            }
            HStack {
                Button("Enable") { perform(.enable) }
                Button("Disable") { perform(.disable) }
                Button("Start") { perform(.start) }
                Button("Stop") { perform(.stop) }
                Button("Restart") { perform(.restart) }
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
