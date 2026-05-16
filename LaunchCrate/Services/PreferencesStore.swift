import Foundation

protocol PreferencesStoring {
    func load() -> AppPreferences
    func save(_ preferences: AppPreferences)
}

struct PreferencesStore: PreferencesStoring {
    private let defaults = UserDefaults.standard
    private let key = "appPreferences"

    func load() -> AppPreferences {
        guard let data = defaults.data(forKey: key), let preferences = try? JSONDecoder().decode(AppPreferences.self, from: data) else {
            return AppPreferences()
        }
        return preferences
    }

    func save(_ preferences: AppPreferences) {
        // TODO: encoding errors are silently swallowed — consider surfacing via logging or alerts
        defaults.set(try? JSONEncoder().encode(preferences), forKey: key)
    }
}
