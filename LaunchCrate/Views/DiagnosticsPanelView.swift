import SwiftUI

struct DiagnosticsPanelView: View {
    let record: LaunchServiceRecord
    var onOpenLog: (LogFile) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(record.diagnostics.summary).font(.headline)
            Text(record.diagnostics.likelyCause)
            ForEach(record.diagnostics.logFiles, id: \.path) { file in
                HStack {
                    Text(file.title)
                    Text(file.path).font(.system(.body, design: .monospaced)).textSelection(.enabled)
                    if file.exists {
                        Button("Open") { onOpenLog(file) }
                    } else {
                        Text("not created yet").foregroundStyle(.secondary)
                    }
                }
            }
            Text(record.diagnostics.rawDetails)
                .font(.system(.body, design: .monospaced))
                .textSelection(.enabled)
        }
    }
}
