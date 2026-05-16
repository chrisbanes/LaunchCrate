import Foundation
import Observation

@Observable
final class PreferencesViewModel {
    private let store: PreferencesStoring
    var showAdvancedFields: Bool
    var sortMode: AppPreferences.SortMode

    init(store: PreferencesStoring) {
        self.store = store
        let preferences = store.load()
        self.showAdvancedFields = preferences.showAdvancedFields
        self.sortMode = preferences.sortMode
    }

    func save() {
        var current = store.load()
        current.showAdvancedFields = showAdvancedFields
        current.sortMode = sortMode
        store.save(current)
    }
}
