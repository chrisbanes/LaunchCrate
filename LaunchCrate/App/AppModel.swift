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

    init(preferencesStore: PreferencesStoring = PreferencesStore()) {
        self.preferences = preferencesStore.load()
    }
}
