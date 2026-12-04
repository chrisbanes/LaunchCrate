import Foundation

struct DiagnosticsEngine {
    var fileExists: (String) -> Bool
    var isExecutable: (String) -> Bool

    /// Mode-bit check: launchd runs daemons as their own user, so the app user's access is irrelevant.
    static func hasAnyExecuteBit(atPath path: String) -> Bool {
        // attributesOfItem does not follow symlinks, so resolve first to read the target's mode.
        let resolved = URL(fileURLWithPath: path).resolvingSymlinksInPath().path
        guard let mode = (try? FileManager.default.attributesOfItem(atPath: resolved))?[.posixPermissions] as? Int else { return false }
        return mode & 0o111 != 0
    }

    func makeDiagnostics(document: LaunchdPlistDocument, runtime: ServiceRuntimeState) -> ServiceDiagnostics {
        var report = diagnose(document: document, runtime: runtime)
        report.logFiles = [("Standard output", document.standardOutPath), ("Standard error", document.standardErrorPath)]
            .compactMap { title, path in path.map { LogFile(title: title, path: $0, exists: fileExists($0)) } }
        return report
    }

    func makeMalformedDiagnostics(lintError: String) -> ServiceDiagnostics {
        ServiceDiagnostics(
            summary: "Malformed plist",
            likelyCause: lintError,
            warnings: ["This file can't be loaded, controlled or edited. Reveal it in Finder or move it to the Trash."],
            rawDetails: lintError
        )
    }

    private func diagnose(document: LaunchdPlistDocument, runtime: ServiceRuntimeState) -> ServiceDiagnostics {
        let candidatePath = document.program ?? document.programArguments.first
        if let candidatePath, !candidatePath.isEmpty, !fileExists(candidatePath) {
            return ServiceDiagnostics(
                summary: "Service failed to start",
                likelyCause: "The configured executable path does not exist.",
                warnings: ["Update the executable path before retrying."],
                rawDetails: runtime.rawOutput
            )
        }
        if let candidatePath, !candidatePath.isEmpty, !isExecutable(candidatePath) {
            return ServiceDiagnostics(
                summary: "Service failed to start",
                likelyCause: "The configured executable is not executable.",
                warnings: ["Run chmod +x \(candidatePath), or point the service at an executable file."],
                rawDetails: runtime.rawOutput
            )
        }

        if runtime.status != .failed {
            return ServiceDiagnostics(
                summary: "Service is healthy",
                likelyCause: "No obvious problems were detected.",
                warnings: [],
                rawDetails: runtime.rawOutput
            )
        }

        return ServiceDiagnostics(
            summary: "Service needs attention",
            likelyCause: failureCause(runtime),
            warnings: ["Review the raw output for more detail."],
            rawDetails: runtime.rawOutput
        )
    }

    private func failureCause(_ runtime: ServiceRuntimeState) -> String {
        if let signal = runtime.lastTerminatingSignal {
            return "The service was terminated by \(ExitStatusMeaning.describe(terminatingSignal: signal))."
        }
        guard let code = runtime.lastExitCode else { return "launchctl reported an unhealthy state." }
        if let meaning = ExitStatusMeaning.describe(exitCode: code) {
            return "The service exited with code \(code) (\(meaning))."
        }
        return "The service exited with code \(code)."
    }
}
