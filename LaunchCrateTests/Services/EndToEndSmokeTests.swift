import XCTest
@testable import LaunchCrate

final class EndToEndSmokeTests: XCTestCase {
    func testAppModelRefreshesRecordsIntoListViewModel() async throws {
        let userDir = ServiceScope.userAgent.plistDirectory.path()
        let plistPath = "\(userDir)/com.example.user.plist"
        let document = LaunchdPlistDocument(label: "com.example.user", program: "/usr/bin/true", programArguments: ["/usr/bin/true"], runAtLoad: true, keepAlive: false, workingDirectory: nil, environmentVariables: [:], standardOutPath: nil, standardErrorPath: nil, startInterval: nil, unmappedValues: [:])

        let repository = LaunchdRepository(
            discovery: .mock(services: [LaunchService(label: "com.example.user", scope: .userAgent, plistPath: plistPath, document: document)]),
            launchctl: LaunchctlClient(processRunner: FixtureProcessRunner()),
            diagnostics: DiagnosticsEngine(fileExists: { _ in true }, isExecutable: { _ in true }),
            privilegePolicy: PrivilegePolicy()
        )
        let model = AppModel(repository: repository, preferencesStore: InMemoryPreferencesStore())

        try await model.refresh()

        XCTAssertEqual(model.listViewModel.visibleRecords.map(\.label), ["com.example.user"])
    }
}
