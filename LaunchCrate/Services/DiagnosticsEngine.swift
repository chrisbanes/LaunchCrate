import Foundation

struct DiagnosticsEngine {
    var fileExists: (String) -> Bool

    func makeDiagnostics(document: LaunchdPlistDocument, runtime: ServiceRuntimeState) -> ServiceDiagnostics {
        let candidatePath = document.program ?? document.programArguments.first
        if let candidatePath, !candidatePath.isEmpty, !fileExists(candidatePath) {
            return ServiceDiagnostics(
                summary: "Service failed to start",
                likelyCause: "The configured executable path does not exist.",
                warnings: ["Update the executable path before retrying."],
                rawDetails: runtime.rawOutput
            )
        }

        if runtime.health == .healthy {
            return ServiceDiagnostics(
                summary: "Service is healthy",
                likelyCause: "No obvious problems were detected.",
                warnings: [],
                rawDetails: runtime.rawOutput
            )
        }

        return ServiceDiagnostics(
            summary: "Service needs attention",
            likelyCause: "launchctl reported an unhealthy state.",
            warnings: ["Review the raw output for more detail."],
            rawDetails: runtime.rawOutput
        )
    }
}
