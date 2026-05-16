import SwiftUI

struct ServiceEditorView: View {
    @Bindable var model: ServiceEditorViewModel

    var body: some View {
        HStack(spacing: 24) {
            Form {
                TextField("Label", text: $model.label)
                TextField("Executable Path", text: $model.program)
                TextField("Arguments", text: $model.arguments)
                Toggle("Run At Load", isOn: $model.runAtLoad)
                Toggle("Keep Alive", isOn: $model.keepAlive)
                TextField("Standard Out", text: $model.standardOutPath)
                TextField("Standard Error", text: $model.standardErrorPath)
            }

            TextEditor(text: .constant(model.rawPreview))
                .font(.system(.body, design: .monospaced))
        }
        .overlay(alignment: .topLeading) {
            if let scopeWarning = model.scopeWarning {
                Text(scopeWarning).foregroundStyle(.orange)
            }
        }
        .overlay(alignment: .bottomLeading) {
            if let validationMessage = model.validationMessage {
                Text(validationMessage).foregroundStyle(.red)
            }
        }
    }
}
