import Foundation

struct LaunchctlError: LocalizedError, Equatable {
    let arguments: [String]
    let exitCode: Int32
    let stderr: String

    var errorDescription: String? {
        "launchctl \(arguments.joined(separator: " ")) failed with exit code \(exitCode): \(stderr.trimmingCharacters(in: .whitespacesAndNewlines))"
    }
}

struct LaunchctlClient {
    let processRunner: ProcessRunning

    /// `launchctl print` exit status for a label that is not loaded in the domain.
    private static let notLoadedExitCode: Int32 = 113

    func domainTarget(for scope: ServiceScope) -> String {
        switch scope {
        case .userAgent, .localAgent:
            return "gui/\(getuid())"
        case .systemDaemon:
            return "system"
        }
    }

    func serviceTarget(for service: LaunchService) -> String {
        "\(domainTarget(for: service.scope))/\(service.label)"
    }

    /// Runs launchctl and throws `LaunchctlError` for any exit status not in `allowedExitCodes`.
    private func run(_ arguments: [String], allowedExitCodes: Set<Int32> = [0]) throws -> ProcessOutput {
        let output = try processRunner.run("/bin/launchctl", arguments: arguments)
        guard allowedExitCodes.contains(output.status) else {
            throw LaunchctlError(arguments: arguments, exitCode: output.status, stderr: output.stderr)
        }
        return output
    }

    /// Labels with a `=> disabled` override in the scope's domain.
    func disabledLabels(scope: ServiceScope) throws -> Set<String> {
        let output = try run(["print-disabled", domainTarget(for: scope)])
        var labels = Set<String>()
        for line in output.stdout.split(separator: "\n") where line.hasSuffix("=> disabled") {
            let parts = line.split(separator: "\"", omittingEmptySubsequences: false)
            if parts.count >= 3 { labels.insert(String(parts[1])) }
        }
        return labels
    }

    func status(for service: LaunchService, disabledLabels: Set<String>) throws -> ServiceRuntimeState {
        let output = try run(
            ["print", serviceTarget(for: service)],
            allowedExitCodes: [0, Self.notLoadedExitCode]
        )
        let isDisabled = disabledLabels.contains(service.label)
        if output.status == Self.notLoadedExitCode {
            return ServiceRuntimeState(status: .stopped, isDisabled: isDisabled, rawOutput: output.stderr)
        }

        // Only top-level lines (one leading tab): nested blocks such as `resource coalition` have their own `state = `.
        var fields: [String: String] = [:]
        for line in output.stdout.split(separator: "\n") where line.hasPrefix("\t") && !line.hasPrefix("\t\t") {
            let pair = line.dropFirst().split(separator: "=", maxSplits: 1)
            guard pair.count == 2 else { continue }
            fields[pair[0].trimmingCharacters(in: .whitespaces)] = pair[1].trimmingCharacters(in: .whitespaces)
        }

        // `N` or `N: NAME`; `(never exited)` has no code.
        let lastExitCode = fields["last exit code"].flatMap { Int($0.prefix { $0 == "-" || $0.isNumber }) }
        let lastTerminatingSignal = fields["last terminating signal"]

        let status: ServiceRuntimeState.Status
        if fields["state"] == "running" {
            status = .running
        } else if lastTerminatingSignal != nil || (lastExitCode ?? 0) != 0 {
            status = .failed
        } else {
            status = .idle
        }

        return ServiceRuntimeState(
            status: status,
            isDisabled: isDisabled,
            lastExitCode: lastExitCode,
            lastTerminatingSignal: lastTerminatingSignal,
            rawOutput: output.stdout
        )
    }

    private func isLoaded(_ service: LaunchService) throws -> Bool {
        try status(for: service, disabledLabels: []).isLoaded
    }

    func bootstrap(_ service: LaunchService) throws {
        _ = try run(["bootstrap", domainTarget(for: service.scope), service.plistPath])
    }

    /// Loads the service if launchd does not know it, then runs it without killing a running instance.
    func start(_ service: LaunchService) throws {
        if try !isLoaded(service) {
            try bootstrap(service)
        }
        _ = try run(["kickstart", serviceTarget(for: service)])
    }

    func stop(_ service: LaunchService) throws {
        _ = try run(["bootout", serviceTarget(for: service)])
    }

    // The load guards skip a step that is already satisfied: bootout of an unloaded label exits 113 and bootstrap of a loaded one fails.
    func enable(_ service: LaunchService) throws {
        _ = try run(["enable", serviceTarget(for: service)])
        if try !isLoaded(service) {
            try bootstrap(service)
        }
    }

    func disable(_ service: LaunchService) throws {
        _ = try run(["disable", serviceTarget(for: service)])
        if try isLoaded(service) {
            try stop(service)
        }
    }

    func restart(_ service: LaunchService) throws {
        _ = try run(["kickstart", "-k", serviceTarget(for: service)])
    }
}
