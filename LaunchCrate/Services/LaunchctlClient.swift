import Foundation

struct LaunchctlClient {
    let processRunner: ProcessRunning

    private func domain(for label: String, scope: ServiceScope) -> String {
        switch scope {
        case .userAgent, .localAgent:
            return "gui/\(getuid())/\(label)"
        case .systemDaemon:
            return "system/\(label)"
        }
    }

    func status(for label: String, scope: ServiceScope) throws -> ServiceRuntimeState {
        let domain = domain(for: label, scope: scope)

        let output = try processRunner.run("/bin/launchctl", arguments: ["print", domain])
        let combined = output.stdout + output.stderr
        let loaded = combined.contains("state = running") || combined.contains("state = waiting")
        let exitCode = combined
            .split(separator: "\n")
            .first(where: { $0.contains("last exit code") })?
            .split(separator: "=")
            .last
            .flatMap { Int($0.trimmingCharacters(in: .whitespaces)) }

        let disabled = combined.contains("disabled = true")

        return ServiceRuntimeState(
            isLoaded: loaded,
            isEnabled: !disabled,
            lastExitCode: exitCode,
            rawOutput: combined,
            health: exitCode == 0 ? .healthy : (exitCode == nil ? .unknown : .failed)
        )
    }

    func enable(label: String, scope: ServiceScope) throws {
        _ = try processRunner.run("/bin/launchctl", arguments: ["enable", domain(for: label, scope: scope)])
    }

    func disable(label: String, scope: ServiceScope) throws {
        _ = try processRunner.run("/bin/launchctl", arguments: ["disable", domain(for: label, scope: scope)])
    }

    func start(label: String, scope: ServiceScope) throws {
        _ = try processRunner.run("/bin/launchctl", arguments: ["kickstart", "-k", domain(for: label, scope: scope)])
    }

    func stop(label: String, scope: ServiceScope) throws {
        _ = try processRunner.run("/bin/launchctl", arguments: ["bootout", domain(for: label, scope: scope)])
    }

    func restart(label: String, scope: ServiceScope) throws {
        try stop(label: label, scope: scope)
        try start(label: label, scope: scope)
    }
}
