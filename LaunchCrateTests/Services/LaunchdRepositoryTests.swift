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

final class StaticProcessRunner: ProcessRunning {
    let state: ServiceRuntimeState
    init(state: ServiceRuntimeState) { self.state = state }
    func run(_ executable: String, arguments: [String]) throws -> ProcessOutput {
        ProcessOutput(status: 0, stdout: state.rawOutput, stderr: "")
    }
}

extension ServiceDiscovery {
    static func mock(services: [LaunchService]) -> ServiceDiscovery {
        ServiceDiscovery(fileManager: MockDiscoveryFileManager(services: services), codec: LaunchdPlistCodec())
    }
}

extension LaunchctlClient {
    static func mock(state: ServiceRuntimeState) -> LaunchctlClient {
        LaunchctlClient(processRunner: StaticProcessRunner(state: state))
    }
}

final class LaunchdRepositoryTests: XCTestCase {
    func testRefreshServicesCombinesDiscoveryRuntimeAndDiagnostics() async throws {
        let userDir = ServiceScope.userAgent.plistDirectory.path()
        let plistPath = "\(userDir)/com.example.user.plist"
        let document = LaunchdPlistDocument(
            label: "com.example.user",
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

        let discovered = [LaunchService(label: "com.example.user", scope: .userAgent, plistPath: plistPath, document: document)]
        let repository = LaunchdRepository(
            discovery: .mock(services: discovered),
            launchctl: .mock(state: .init(isLoaded: true, isEnabled: true, lastExitCode: 0, rawOutput: "state = running\nlast exit code = 0\ndisabled = false\n", health: .healthy)),
            diagnostics: DiagnosticsEngine(fileExists: { _ in true }),
            privilegePolicy: PrivilegePolicy()
        )

        let services = try await repository.refreshServices()

        XCTAssertEqual(services.first?.runtime.health, .healthy)
        XCTAssertEqual(services.first?.diagnostics.summary, "Service is healthy")
    }

    func testRefreshServicesSetsPrivilegesCorrectly() async throws {
        let userDir = ServiceScope.userAgent.plistDirectory.path()
        let plistPath = "\(userDir)/com.example.user.plist"
        let document = LaunchdPlistDocument(
            label: "com.example.user",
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

        let discovered = [LaunchService(label: "com.example.user", scope: .userAgent, plistPath: plistPath, document: document)]
        let repository = LaunchdRepository(
            discovery: .mock(services: discovered),
            launchctl: .mock(state: .init(isLoaded: true, isEnabled: true, lastExitCode: 0, rawOutput: "state = running\nlast exit code = 0\ndisabled = false\n", health: .healthy)),
            diagnostics: DiagnosticsEngine(fileExists: { _ in true }),
            privilegePolicy: PrivilegePolicy()
        )

        let services = try await repository.refreshServices()

        XCTAssertTrue(services.first?.canEdit == true)
        XCTAssertTrue(services.first?.canControl == true)
    }
}
