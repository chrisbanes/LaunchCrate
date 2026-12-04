import XCTest
@testable import LaunchCrate

/// In-memory plist store keyed by full path, so discovery rediscovers what the repository writes.
final class MockDiscoveryFileManager: FileManaging {
    private(set) var files: [String: Data]
    private(set) var writes: [String] = []
    private(set) var trashed: [URL] = []
    var writeError: Error?

    /// `extraFiles` holds raw bytes by full path, such as malformed plists.
    init(services: [LaunchService], extraFiles: [String: Data] = [:]) {
        files = Dictionary(uniqueKeysWithValues: services.map { ($0.plistPath, try! LaunchdPlistCodec().encode($0.document)) })
            .merging(extraFiles) { _, extra in extra }
    }
    func contentsOfDirectory(atPath path: String) throws -> [String] {
        files.keys.filter { ($0 as NSString).deletingLastPathComponent == (path as NSString).standardizingPath }
            .map { ($0 as NSString).lastPathComponent }
    }
    func contents(atPath path: String) -> Data? { files[path] }
    func fileExists(atPath path: String) -> Bool { files[path] != nil }
    func write(_ data: Data, toFile path: String) throws {
        if let writeError { throw writeError }
        files[path] = data
        writes.append(path)
    }
    func trashItem(at url: URL) throws -> URL? {
        files[url.path()] = nil
        trashed.append(url)
        return URL(filePath: "/fake/.Trash").appending(path: url.lastPathComponent)
    }
}

extension ServiceDiscovery {
    static func mock(services: [LaunchService]) -> ServiceDiscovery {
        mock(MockDiscoveryFileManager(services: services))
    }

    /// The default lint stub keeps tests from running the real `plutil` on undecodable fixtures.
    static func mock(_ fileManager: MockDiscoveryFileManager, lintRunner: ProcessRunning = StubProcessRunner(output: ProcessOutput(status: 0, stdout: "", stderr: ""))) -> ServiceDiscovery {
        ServiceDiscovery(fileManager: fileManager, codec: LaunchdPlistCodec(), processRunner: lintRunner)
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
            diagnostics: DiagnosticsEngine(fileExists: { _ in true }, isExecutable: { _ in true }),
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
            diagnostics: DiagnosticsEngine(fileExists: { _ in true }, isExecutable: { _ in true }),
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
            diagnostics: DiagnosticsEngine(fileExists: { _ in true }, isExecutable: { _ in true }),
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

    // MARK: - Save, create and delete

    private let notLoaded: (name: String, status: Int32) = ("launchctl-print-not-found", 113)
    private let loaded: (name: String, status: Int32) = ("launchctl-print-idle-exit0", 0)
    private let agentsDirectory = ServiceScope.userAgent.plistDirectory.path()

    private func lifecycle(
        _ services: [LaunchService] = [],
        loaded isLoaded: Bool
    ) -> (LaunchdRepository, MockDiscoveryFileManager, FixtureProcessRunner) {
        let files = MockDiscoveryFileManager(services: services)
        let runner = FixtureProcessRunner(printFixture: isLoaded ? loaded : notLoaded)
        let repository = LaunchdRepository(
            discovery: .mock(files),
            launchctl: LaunchctlClient(processRunner: runner),
            diagnostics: DiagnosticsEngine(fileExists: { _ in true }, isExecutable: { _ in true }),
            privilegePolicy: PrivilegePolicy()
        )
        return (repository, files, runner)
    }

    private func target(_ label: String) -> String { "gui/\(getuid())/\(label)" }

    func testSaveWritesExistingPathWhenFileNameDiffersFromLabel() throws {
        let path = URL(filePath: agentsDirectory).appending(path: "custom-name.plist").path()
        let service = LaunchService(label: "com.example.renamed", scope: .userAgent, plistPath: path, document: mockDocument(label: "com.example.renamed"))
        let (repository, files, _) = lifecycle([service], loaded: false)
        var document = service.document
        document.programArguments = ["/bin/echo", "hi"]

        try repository.saveUserService(service, document: document)

        XCTAssertEqual(files.writes, [path])
        XCTAssertEqual(Array(files.files.keys), [path])
        XCTAssertEqual(try LaunchdPlistCodec().decode(XCTUnwrap(files.files[path])).programArguments, ["/bin/echo", "hi"])
    }

    func testSaveReloadsLoadedService() throws {
        let service = mockServices(["com.example.test"])[0]
        let (repository, files, runner) = lifecycle([service], loaded: true)

        try repository.saveUserService(service, document: service.document)

        let t = target("com.example.test")
        XCTAssertEqual(runner.calls, [["print", t], ["bootout", t], ["bootstrap", "gui/\(getuid())", service.plistPath]])
        XCTAssertEqual(files.writes, [service.plistPath])
    }

    func testSaveLeavesUnloadedServiceUnloaded() throws {
        let service = mockServices(["com.example.test"])[0]
        let (repository, files, runner) = lifecycle([service], loaded: false)

        try repository.saveUserService(service, document: service.document)

        XCTAssertEqual(runner.calls, [["print", target("com.example.test")]])
        XCTAssertEqual(files.writes, [service.plistPath])
    }

    func testCreateRejectsInvalidLabel() {
        let (repository, files, runner) = lifecycle(loaded: false)
        for label in ["bad label", "../evil", "a/b", "", "ok\n"] {
            XCTAssertThrowsError(try repository.createUserService(mockDocument(label: label))) {
                XCTAssertEqual($0 as? ServiceLifecycleError, .invalidLabel(label))
            }
        }
        XCTAssertEqual(files.writes, [])
        XCTAssertEqual(runner.calls, [])
    }

    func testCreateRejectsExistingFile() {
        let existing = mockServices(["com.example.new"])[0]
        let (repository, files, runner) = lifecycle([existing], loaded: false)

        XCTAssertThrowsError(try repository.createUserService(mockDocument(label: "com.example.new"))) {
            XCTAssertEqual($0 as? ServiceLifecycleError, .fileExists(existing.plistPath))
        }
        XCTAssertEqual(files.writes, [])
        XCTAssertFalse(runner.calls.contains { $0.first == "bootstrap" })
    }

    func testCreateRejectsLabelLaunchdKnows() {
        let (repository, files, runner) = lifecycle(loaded: true)

        XCTAssertThrowsError(try repository.createUserService(mockDocument(label: "com.example.new"))) {
            XCTAssertEqual($0 as? ServiceLifecycleError, .labelInUse("com.example.new"))
        }
        XCTAssertEqual(files.writes, [])
        XCTAssertEqual(runner.calls, [["print", target("com.example.new")]])
    }

    func testCreateWritesThenEnablesAndBootstraps() throws {
        let (repository, files, runner) = lifecycle(loaded: false)
        let path = URL(filePath: agentsDirectory).appending(path: "com.example.new.plist").path()

        let service = try repository.createUserService(mockDocument(label: "com.example.new"))

        let t = target("com.example.new")
        XCTAssertEqual(files.writes, [path])
        XCTAssertEqual(runner.calls, [["print", t], ["enable", t], ["print", t], ["bootstrap", "gui/\(getuid())", path]])
        XCTAssertEqual(service.id, "userAgent:com.example.new")
        XCTAssertEqual(try repository.discovery.discoverServices().map(\.id), [service.id], "created file is rediscovered under the same id")
    }

    func testDeleteBootsOutLoadedServiceAndTrashesPlist() throws {
        let service = mockServices(["com.example.test"])[0]
        let (repository, files, runner) = lifecycle([service], loaded: true)

        try repository.deleteUserService(service)

        let t = target("com.example.test")
        XCTAssertEqual(runner.calls, [["print", t], ["bootout", t]])
        XCTAssertEqual(files.trashed, [URL(filePath: service.plistPath)])
        XCTAssertNil(files.files[service.plistPath])
    }

    func testDeleteIgnoresNotLoaded() throws {
        let service = mockServices(["com.example.test"])[0]
        let (repository, files, runner) = lifecycle([service], loaded: false)

        try repository.deleteUserService(service)

        XCTAssertEqual(runner.calls, [["print", target("com.example.test")]])
        XCTAssertEqual(files.trashed, [URL(filePath: service.plistPath)])
    }

    func testDeleteDoesNotTrashWhenBootoutFails() {
        let service = mockServices(["com.example.test"])[0]
        let (repository, files, runner) = lifecycle([service], loaded: true)
        runner.subcommandOutputs["bootout"] = ProcessOutput(status: 5, stdout: "", stderr: "Boot-out failed: 5: Input/output error")

        XCTAssertThrowsError(try repository.deleteUserService(service)) { XCTAssertTrue($0 is LaunchctlError) }
        XCTAssertEqual(files.trashed, [])
    }

    func testDeleteMalformedTrashesWithoutLaunchctl() throws {
        let path = URL(filePath: agentsDirectory).appending(path: "bad.plist").path()
        let service = LaunchService(label: "bad.plist", scope: .userAgent, plistPath: path, document: mockDocument(label: "bad.plist"), lintError: "x")
        let (repository, files, runner) = lifecycle([service], loaded: true)

        try repository.deleteUserService(service)

        XCTAssertEqual(runner.calls, [])
        XCTAssertEqual(files.trashed, [URL(filePath: path)])
        XCTAssertNil(files.files[path])
    }

    func testDeleteMalformedOutsideUserScopeIsRejected() {
        let service = LaunchService(label: "bad.plist", scope: .localAgent, plistPath: "/Library/LaunchAgents/bad.plist", document: mockDocument(label: "bad.plist"), lintError: "x")
        let (repository, files, runner) = lifecycle([service], loaded: true)

        XCTAssertThrowsError(try repository.deleteUserService(service)) { XCTAssertEqual($0 as? ServiceLifecycleError, .notEditable) }
        XCTAssertEqual(files.trashed, [])
        XCTAssertEqual(runner.calls, [])
    }

    func testLifecycleRejectsNonUserScope() {
        let service = LaunchService(label: "com.example.local", scope: .localAgent, plistPath: "/Library/LaunchAgents/com.example.local.plist", document: mockDocument(label: "com.example.local"))
        let (repository, files, runner) = lifecycle([service], loaded: true)

        XCTAssertThrowsError(try repository.saveUserService(service, document: service.document)) { XCTAssertEqual($0 as? ServiceLifecycleError, .notEditable) }
        XCTAssertThrowsError(try repository.deleteUserService(service)) { XCTAssertEqual($0 as? ServiceLifecycleError, .notEditable) }
        XCTAssertEqual(files.writes, [])
        XCTAssertEqual(files.trashed, [])
        XCTAssertEqual(runner.calls, [])
    }

    func testLifecycleErrorDescriptions() {
        XCTAssertEqual(ServiceLifecycleError.invalidLabel("a b").errorDescription, "Label \"a b\" may contain only letters, numbers, periods, underscores and hyphens.")
        XCTAssertEqual(ServiceLifecycleError.fileExists("/x.plist").errorDescription, "A file already exists at /x.plist.")
        XCTAssertEqual(ServiceLifecycleError.labelInUse("a").errorDescription, "launchd already has a service labelled a.")
        XCTAssertEqual(ServiceLifecycleError.notEditable.errorDescription, "Only user LaunchAgents can be changed.")
    }

    // Callers keep the user's form open unless the error says the plist was written.

    func testLaunchdFailureAfterWriteIsPlistWrittenError() {
        let service = mockServices(["com.example.test"])[0]
        let (repository, files, runner) = lifecycle([service], loaded: true)
        runner.subcommandOutputs["bootstrap"] = ProcessOutput(status: 5, stdout: "", stderr: "Bootstrap failed")

        XCTAssertThrowsError(try repository.saveUserService(service, document: service.document)) {
            XCTAssertTrue(($0 as? PlistWrittenError)?.underlying is LaunchctlError)
        }
        XCTAssertThrowsError(try repository.createUserService(mockDocument(label: "com.example.new"))) {
            XCTAssertEqual(($0 as? ServiceLifecycleError), .labelInUse("com.example.new"), "pre-write checks are not wrapped")
        }
        runner.printFixture = notLoaded
        runner.subcommandOutputs["enable"] = ProcessOutput(status: 5, stdout: "", stderr: "Enable failed")
        XCTAssertThrowsError(try repository.createUserService(mockDocument(label: "com.example.new"))) {
            XCTAssertTrue(($0 as? PlistWrittenError)?.underlying is LaunchctlError)
        }
        XCTAssertEqual(files.writes.count, 2)
    }

    func testFailuresBeforeWriteAreNotPlistWrittenError() {
        let service = mockServices(["com.example.test"])[0]
        let (repository, files, runner) = lifecycle([service], loaded: false)
        files.writeError = CocoaError(.fileWriteNoPermission)

        XCTAssertThrowsError(try repository.saveUserService(service, document: service.document)) {
            XCTAssertEqual(($0 as? CocoaError)?.code, .fileWriteNoPermission)
        }
        XCTAssertThrowsError(try repository.createUserService(mockDocument(label: "com.example.new"))) {
            XCTAssertEqual(($0 as? CocoaError)?.code, .fileWriteNoPermission)
        }

        files.writeError = nil
        runner.printFixture = ("launchctl-print-not-found", 5) // unexpected status from the pre-write check
        XCTAssertThrowsError(try repository.createUserService(mockDocument(label: "com.example.new"))) {
            XCTAssertTrue($0 is LaunchctlError)
        }
        XCTAssertEqual(files.writes, [])
    }

    func testRefreshListsMalformedEntryWithoutLaunchctl() async throws {
        let brokenPath = "\(ServiceScope.userAgent.plistDirectory.path())/broken.plist"
        let lint = StubProcessRunner(output: ProcessOutput(status: 1, stdout: "", stderr: "\(brokenPath): (Close tag on line 10 does not match open tag array)\n"))
        let runner = FixtureProcessRunner()
        let repository = LaunchdRepository(
            discovery: .mock(MockDiscoveryFileManager(services: mockServices(["com.example.good"]), extraFiles: [brokenPath: try malformedFixtureData()]), lintRunner: lint),
            launchctl: LaunchctlClient(processRunner: runner),
            diagnostics: DiagnosticsEngine(fileExists: { _ in true }, isExecutable: { _ in true }),
            privilegePolicy: PrivilegePolicy()
        )

        let records = try await repository.refreshServices()

        XCTAssertEqual(records.count, 2)
        let broken = try XCTUnwrap(records.first { $0.label == "broken.plist" })
        XCTAssertEqual(broken.lintError, "(Close tag on line 10 does not match open tag array)")
        XCTAssertFalse(broken.canEdit)
        XCTAssertFalse(broken.canControl)
        XCTAssertEqual(broken.runtime.status, .stopped)
        XCTAssertEqual(broken.diagnostics.summary, "Malformed plist")
        XCTAssertEqual(broken.diagnostics.likelyCause, "(Close tag on line 10 does not match open tag array)")
        XCTAssertEqual(runner.calls.filter { $0.first == "print" }, [["print", "gui/\(getuid())/com.example.good"]])
    }
}
