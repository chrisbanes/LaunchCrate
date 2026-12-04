import SwiftUI

struct EditServiceView: View {
    let onSave: (LaunchdPlistDocument) -> Void
    let onCancel: () -> Void
    @State private var model: ServiceEditorViewModel

    init(record: LaunchServiceRecord, onSave: @escaping (LaunchdPlistDocument) -> Void, onCancel: @escaping () -> Void) {
        self.onSave = onSave
        self.onCancel = onCancel
        self._model = State(wrappedValue: ServiceEditorViewModel(record: record, privilegePolicy: PrivilegePolicy()))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Edit \(model.label)").font(.title2.weight(.semibold))
            ServiceEditorView(model: model)
            HStack {
                if let saveNote = model.saveNote {
                    Text(saveNote).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Cancel", role: .cancel, action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Button("Save") { onSave(model.builtDocument) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!model.canSave)
            }
        }
        .padding(24)
    }
}
