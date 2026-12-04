import Foundation

/// A failed launchd action: a plain-language summary plus the raw `launchctl` failure, when there is one, for Details.
struct ActionFailure: Equatable {
    let summary: String
    let details: LaunchctlError?

    init(verb: String, error: Error) {
        // Lifecycle failures after the plist was written wrap the launchctl error.
        details = (error as? LaunchctlError) ?? ((error as? PlistWrittenError)?.underlying as? LaunchctlError)
        summary = "Couldn't \(verb): \(details.map(Self.reason) ?? error.localizedDescription)"
    }

    // Meanings from `launchctl error <n>`.
    private static func reason(for error: LaunchctlError) -> String {
        switch error.exitCode {
        case 113: return "service not found in your session"
        case 1, 150: return "permission denied"
        case 5: return "launchd reported an input/output error"
        case 37: return "another operation is already in progress"
        case 119: return "the service is disabled"
        case 125: return "this domain doesn't support that action"
        default:
            let line = error.stderr.split(separator: "\n")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .first { !$0.isEmpty }
            return line ?? "launchctl exited with code \(error.exitCode)"
        }
    }
}

extension LaunchctlError {
    var command: String { "launchctl " + arguments.joined(separator: " ") }
}
