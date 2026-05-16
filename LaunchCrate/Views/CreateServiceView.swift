import SwiftUI

struct CreateServiceView: View {
    let onCreate: (LaunchdPlistDocument) -> Void
    @State private var model = ServiceEditorViewModel(record: nil, privilegePolicy: PrivilegePolicy())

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
