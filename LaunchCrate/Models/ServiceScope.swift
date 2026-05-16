import Foundation

enum ServiceScope: String, CaseIterable, Codable {
    case userAgent
    case localAgent
    case systemDaemon

    var plistDirectory: URL {
        switch self {
        case .userAgent:
            return FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library/LaunchAgents")
        case .localAgent:
            return URL(filePath: "/Library/LaunchAgents")
        case .systemDaemon:
            return URL(filePath: "/Library/LaunchDaemons")
        }
    }
}
