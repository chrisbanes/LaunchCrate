import Foundation
@testable import LaunchCrate

final class InMemoryPreferencesStore: PreferencesStoring {
    var savedPreferences: AppPreferences?
    func load() -> AppPreferences { savedPreferences ?? AppPreferences() }
    func save(_ preferences: AppPreferences) { savedPreferences = preferences }
}
