import Foundation

struct ServiceRuntimeState: Equatable {
    enum Health: Equatable {
        case healthy
        case warning
        case failed
        case unknown
    }

    var isLoaded: Bool
    var isEnabled: Bool
    var lastExitCode: Int?
    var rawOutput: String
    var health: Health
}
