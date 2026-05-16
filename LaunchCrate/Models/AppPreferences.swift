import Foundation

struct AppPreferences: Equatable, Codable {
    enum SortMode: String, Codable, CaseIterable {
        case label
        case health
    }

    var showAdvancedFields = false
    var sortMode: SortMode = .label
    var defaultScope: ServiceScope? = nil
    var verboseDiagnostics = false
}
