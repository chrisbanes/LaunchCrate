import SwiftUI

struct DiagnosticsPanelView: View {
    let record: LaunchServiceRecord

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(record.diagnostics.summary).font(.headline)
            Text(record.diagnostics.likelyCause)
            Text(record.diagnostics.rawDetails)
                .font(.system(.body, design: .monospaced))
                .textSelection(.enabled)
        }
    }
}
