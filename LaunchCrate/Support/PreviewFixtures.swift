import Foundation

func sampleRecord(
    label: String,
    scope: ServiceScope = .userAgent,
    status: ServiceRuntimeState.Status = .running,
    canEdit: Bool = true,
    canControl: Bool = true,
    lintError: String? = nil
) -> LaunchServiceRecord {
    let document = LaunchdPlistDocument(
        label: label,
        program: "/usr/bin/true",
        programArguments: ["/usr/bin/true"],
        runAtLoad: true,
        keepAlive: false,
        workingDirectory: nil,
        environmentVariables: [:],
        standardOutPath: "/tmp/out.log",
        standardErrorPath: "/tmp/err.log",
        startInterval: nil,
        unmappedValues: [:]
    )

    return LaunchService(label: label, scope: scope, plistPath: "/tmp/\(label).plist", document: document, lintError: lintError).with(
        runtime: .init(status: status, lastExitCode: status == .failed ? 78 : nil),
        diagnostics: .init(summary: status == .failed ? "Service needs attention" : "Service is healthy", likelyCause: "Preview only", warnings: [], rawDetails: ""),
        canEdit: canEdit,
        canControl: canControl
    )
}
