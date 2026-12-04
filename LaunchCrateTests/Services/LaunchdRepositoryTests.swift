import XCTest
@testable import LaunchCrate

final class MockDiscoveryFileManager: FileManaging {
    let services: [LaunchService]
    init(services: [LaunchService]) { self.services = services }
    func contentsOfDirectory(atPath path: String) throws -> [String] {
        services.filter { $0.scope.plistDirectory.path() == path }.map { URL(filePath: $0.plistPath).lastPathComponent }
    }
    func contents(atPath path: String) -> Data? {
        guard let service = services.first(where: { $0.plistPath == path }) else { return nil }
        return try? LaunchdPlistCodec().encode(service.document)
    }
}

extension ServiceDiscovery {
    static func mock(services: [LaunchService]) -> ServiceDiscovery {
        ServiceDiscovery(fileManager: MockDiscoveryFileManager(services: services), codec: LaunchdPlistCodec())
    }
}

func mockDocument(label: String = "com.example.test") -> LaunchdPlistDocument {
    LaunchdPlistDocument(
        label: label, program: "/usr/bin/true", programArguments: ["/usr/bin/true"],
        runAtLoad: true, keepAlive: false, workingDirectory: nil, environmentVariables: [:],
        standardOutPath: nil, standardErrorPath: nil, startInterval: nil, unmappedValues: [:]
    )
}

func mockServices(_ labels: [String]) -> [LaunchService] {
    labels.map { label in
        let dir = ServiceScope.userAgent.plistDirectory.path()
        return LaunchService(label: label, scope: .userAgent, plistPath: "\(dir)/\(label).plist", document: mockDocument(label: label))
    }
}

final class LaunchdRepositoryTests: XCTestCase {
    func testRefreshServicesCombinesDiscoveryRuntimeAndDiagnostics() async throws {
        let discovered = mockServices(["com.example.user"])
        let repository = LaunchdRepository(
            discovery: .mock(services: discovered),
            launchctl: LaunchctlClient(processRunner: FixtureProcessRunner()),
            diagnostics: DiagnosticsEngine(fileExists: { _ in true }),
            privilegePolicy: PrivilegePolicy()
        )

        let services = try await repository.refreshServices()

        XCTAssertEqual(services.first?.runtime.status, .running)
        XCTAssertEqual(services.first?.diagnostics.summary, "Service is healthy")
    }

    func testRefreshServicesSetsPrivilegesCorrectly() async throws {
        let discovered = mockServices(["com.example.user"])
        let repository = LaunchdRepository(
            discovery: .mock(services: discovered),
            launchctl: LaunchctlClient(processRunner: FixtureProcessRunner()),
            diagnostics: DiagnosticsEngine(fileExists: { _ in true }),
            privilegePolicy: PrivilegePolicy()
        )

        let services = try await repository.refreshServices()

        XCTAssertTrue(services.first?.canEdit == true)
        XCTAssertTrue(services.first?.canControl == true)
    }

    private func repository(services: [LaunchService], runner: FixtureProcessRunner) -> LaunchdRepository {
        LaunchdRepository(
            discovery: .mock(services: services),
            launchctl: LaunchctlClient(processRunner: runner),
            diagnostics: DiagnosticsEngine(fileExists: { _ in true }),
            privilegePolicy: PrivilegePolicy()
        )
    }

    func testRefreshFetchesDisabledLabelsOncePerDomain() async throws {
        let daemon = LaunchService(label: "com.example.daemon", scope: .systemDaemon, plistPath: "/Library/LaunchDaemons/com.example.daemon.plist", document: mockDocument(label: "com.example.daemon"))
        let runner = FixtureProcessRunner()

        _ = try await repository(services: mockServices(["a", "b", "c"]) + [daemon], runner: runner).refreshServices()

        let printDisabledCalls = runner.calls.filter { $0.first == "print-disabled" }
        XCTAssertEqual(printDisabledCalls.sorted { $0[1] < $1[1] }, [["print-disabled", "gui/\(getuid())"], ["print-disabled", "system"]])
    }

    func testRefreshFetchesDisabledLabelsOnceForUserServicesOnly() async throws {
        let runner = FixtureProcessRunner()

        _ = try await repository(services: mockServices(["a", "b", "c"]), runner: runner).refreshServices()

        XCTAssertEqual(runner.calls.filter { $0.first == "print-disabled" }, [["print-disabled", "gui/\(getuid())"]])
        XCTAssertEqual(runner.calls.filter { $0.first == "print" }.count, 3)
    }

    func testRefreshMarksDisabledServices() async throws {
        let services = try await repository(services: mockServices(["dev.launchcrate.test.fixture", "dev.launchcrate.test.fixture2"]), runner: FixtureProcessRunner()).refreshServices()

        XCTAssertEqual(Dictionary(uniqueKeysWithValues: services.map { ($0.label, $0.runtime.isDisabled) }), ["dev.launchcrate.test.fixture": true, "dev.launchcrate.test.fixture2": false])
    }
}
