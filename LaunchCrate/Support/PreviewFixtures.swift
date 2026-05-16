import Foundation

func sampleRecord(
    label: String,
    scope: ServiceScope = .userAgent,
    health: ServiceRuntimeState.Health = .healthy,
    canEdit: Bool = true,
    canControl: Bool = true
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

    return LaunchService(label: label, scope: scope, plistPath: "/tmp/\(label).plist", document: document).with(
        runtime: .init(isLoaded: health == .healthy, isEnabled: true, lastExitCode: health == .failed ? 78 : 0, rawOutput: "state = running", health: health),
        diagnostics: .init(summary: health == .healthy ? "Service is healthy" : "Service needs attention", likelyCause: "Preview only", warnings: [], rawDetails: "state = running"),
        canEdit: canEdit,
        canControl: canControl
    )
}
