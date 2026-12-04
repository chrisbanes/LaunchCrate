import SwiftUI

struct PreferencesView: View {
    @Bindable var model: PreferencesViewModel

    var body: some View {
        Form {
            Toggle("Show advanced fields", isOn: $model.showAdvancedFields)
            Picker("Sort services", selection: $model.sortMode) {
                ForEach(AppPreferences.SortMode.allCases, id: \.self) { mode in
                    Text(mode.rawValue.capitalized).tag(mode)
                }
            }
        }
        .padding(24)
        .onChange(of: model.showAdvancedFields) { model.save() }
        .onChange(of: model.sortMode) { model.save() }
    }
}
