import XCTest
@testable import LaunchCrate

final class ServicesListViewModelTests: XCTestCase {
    func testFailedFilterKeepsOnlyUnhealthyRecords() {
        let healthy = makeRecord(label: "healthy", health: .healthy)
        let failed = makeRecord(label: "failed", health: .failed)
        let model = ServicesListViewModel(records: [healthy, failed])

        model.sidebarSelection = .failed

        XCTAssertEqual(model.visibleRecords.map(\.label), ["failed"])
    }
}

private func makeRecord(label: String, health: ServiceRuntimeState.Health) -> LaunchServiceRecord {
    let document = LaunchdPlistDocument(
        label: label,
        program: "/usr/bin/true",
        programArguments: ["/usr/bin/true"],
        runAtLoad: true,
        keepAlive: false,
        workingDirectory: nil,
        environmentVariables: [:],
        standardOutPath: nil,
        standardErrorPath: nil,
        startInterval: nil,
        unmappedValues: [:]
    )

    return LaunchService(label: label, scope: .userAgent, plistPath: "/tmp/\(label).plist", document: document).with(
        runtime: .init(isLoaded: health == .healthy, isEnabled: true, lastExitCode: health == .failed ? 78 : 0, rawOutput: "state = running", health: health),
        diagnostics: .init(summary: health == .healthy ? "Service is healthy" : "Service needs attention", likelyCause: "Test fixture", warnings: [], rawDetails: "state = running"),
        canEdit: true,
        canControl: true
    )
}
