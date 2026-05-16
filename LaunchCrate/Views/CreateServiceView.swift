import SwiftUI

struct CreateServiceView: View {
    let onCreate: (LaunchdPlistDocument) -> Void
    let privilegePolicy: PrivilegePolicy
    @State private var model: ServiceEditorViewModel

    init(onCreate: @escaping (LaunchdPlistDocument) -> Void, privilegePolicy: PrivilegePolicy = PrivilegePolicy()) {
        self.onCreate = onCreate
        self.privilegePolicy = privilegePolicy
        self._model = State(wrappedValue: ServiceEditorViewModel(record: nil, privilegePolicy: privilegePolicy))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Create LaunchAgent").font(.title2.weight(.semibold))
            ServiceEditorView(model: model)
            HStack {
                Spacer()
                Button("Create LaunchAgent") { onCreate(model.builtDocument) }
                    .disabled(!model.canSave)
            }
        }
        .padding(24)
    }
}
