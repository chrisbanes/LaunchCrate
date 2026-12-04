import Foundation
import os

protocol PreferencesStoring {
    func load() -> AppPreferences
    func save(_ preferences: AppPreferences)
}

struct PreferencesStore: PreferencesStoring {
    private let defaults = UserDefaults.standard
    private let key = "appPreferences"
    private let logger = Logger(subsystem: "dev.launchcrate.app", category: "Preferences")

    func load() -> AppPreferences {
        guard let data = defaults.data(forKey: key),
              let preferences = try? JSONDecoder().decode(AppPreferences.self, from: data) else {
            return AppPreferences()
        }
        return preferences
    }

    func save(_ preferences: AppPreferences) {
        do {
            let data = try JSONEncoder().encode(preferences)
            defaults.set(data, forKey: key)
        } catch {
            logger.error("Failed to encode preferences: \(error.localizedDescription)")
        }
    }
}
