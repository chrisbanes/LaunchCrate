import Foundation
import Observation

@Observable
final class AppModel {
    enum SidebarSelection: Hashable {
        case allServices
        case userAgents
        case localAgents
        case systemDaemons
        case failed
        case preferences
    }

    var sidebarSelection: SidebarSelection = .allServices
    var preferences: AppPreferences

    private let preferencesStore: PreferencesStoring

    init(preferencesStore: PreferencesStoring = PreferencesStore()) {
        self.preferencesStore = preferencesStore
        self.preferences = preferencesStore.load()
    }

    func savePreferences() {
        preferencesStore.save(preferences)
    }
}
