import XCTest
@testable import LaunchCrate

/// Drives throwaway `dev.launchcrate.test.<hex>` agents through real launchd.
/// Opt-in only: `TEST_RUNNER_LAUNCHCRATE_LIVE_TESTS=1 xcodebuild test ...`. CI never sets it.
final class LaunchdLifecycleLiveTests: XCTestCase {
    private let runner = ProcessRunner()
    private lazy var client = LaunchctlClient(processRunner: runner)
    private let domain = "gui/\(getuid())"
    private let files = TrashRecordingFileManager()
    private lazy var repository = LaunchdRepository(
        discovery: ServiceDiscovery(fileManager: files, codec: LaunchdPlistCodec()),
        launchctl: client,
        diagnostics: DiagnosticsEngine(fileExists: { _ in true }, isExecutable: { _ in true }),
        privilegePolicy: PrivilegePolicy()
    )

    override func setUpWithError() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["LAUNCHCRATE_LIVE_TESTS"] == "1", "Set LAUNCHCRATE_LIVE_TESTS=1 to run live launchd tests")
    }

    func testLifecycle() throws {
        let service = try makeAgent(programArguments: ["/bin/sleep", "600"])
        try expect(service, .stopped)

        try client.start(service)
        try expect(service, .running)

        try client.stop(service)
        try expect(service, .stopped)

        try client.start(service)
        try expect(service, .running)

        try client.disable(service)
        try expect(service, .stopped, disabled: true)

        try client.enable(service)
        let enabled = try expect(service, .idle)
        XCTAssertNil(enabled.lastExitCode, "never exited")

        try client.restart(service)
        try expect(service, .running)
    }

    func testFailingAgentReportsFailed() throws {
        let service = try makeAgent(programArguments: ["/usr/bin/false"])

        try client.start(service)
        let state = try expect(service, .failed)
        XCTAssertEqual(state.lastExitCode, 1)
    }

    func testSaveReloadsLoadedAndLeavesUnloaded() throws {
        var service = try makeAgent(programArguments: ["/bin/sleep", "600"], fileName: { "renamed-\($0).plist" })
        let directory = URL(filePath: service.plistPath).deletingLastPathComponent()
        try client.start(service)
        try expect(service, .running)

        var document = try readDocument(service)
        document.programArguments = ["/bin/sleep", "601"]
        try repository.saveUserService(service, document: document)
        try expect(service, .idle) // reloaded; RunAtLoad is false

        let print = try runner.run("/bin/launchctl", arguments: ["print", "\(domain)/\(service.label)"])
        XCTAssertTrue(print.stdout.contains("601"), "launchd runs the saved config:\n\(print.stdout)")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: directory.path), ["renamed-\(service.label).plist"])
        XCTAssertEqual(try readDocument(service).programArguments, ["/bin/sleep", "601"])

        try client.stop(service)
        try expect(service, .stopped)
        document.programArguments = ["/bin/sleep", "602"]
        service = LaunchService(label: service.label, scope: .userAgent, plistPath: service.plistPath, document: document)
        try repository.saveUserService(service, document: document)
        try expect(service, .stopped)
        XCTAssertEqual(try readDocument(service).programArguments, ["/bin/sleep", "602"])
    }

    func testDeleteUnloadsAndTrashes() throws {
        let service = try makeAgent(programArguments: ["/bin/sleep", "600"])
        try client.start(service)
        try expect(service, .running)

        try repository.deleteUserService(service)

        try expect(service, .stopped)
        XCTAssertFalse(FileManager.default.fileExists(atPath: service.plistPath))
        let trashed = try XCTUnwrap(files.trashed.first)
        XCTAssertTrue(FileManager.default.fileExists(atPath: trashed.path))
        XCTAssertTrue(trashed.path.contains("/.Trash/"), trashed.path)
        XCTAssertTrue(trashed.lastPathComponent.hasPrefix(service.label), trashed.lastPathComponent)
    }

    private func readDocument(_ service: LaunchService) throws -> LaunchdPlistDocument {
        try LaunchdPlistCodec().decode(Data(contentsOf: URL(filePath: service.plistPath)))
    }

    /// Writes the agent's plist to a fresh temp dir. Teardown is registered before any launchctl call
    /// and also removes anything the test moved to the Trash, leaving the user's Trash as it was.
    /// launchd keeps an `enable` as a permanent override entry, so teardown only enables a label left disabled.
    private func makeAgent(programArguments: [String], fileName: (String) -> String = { "\($0).plist" }) throws -> LaunchService {
        let label = String(format: "dev.launchcrate.test.%08x", UInt32.random(in: .min ... .max))
        let directory = FileManager.default.temporaryDirectory.appending(path: label)
        let target = "\(domain)/\(label)"
        addTeardownBlock { [runner, files, domain] in
            _ = try? runner.run("/bin/launchctl", arguments: ["bootout", target])
            try? FileManager.default.removeItem(at: directory)
            for url in files.trashed {
                try? FileManager.default.removeItem(at: url)
                XCTAssertFalse(FileManager.default.fileExists(atPath: url.path), "left in Trash: \(url.path)")
                print("LAUNCHCRATE_TRASHED \(url.path)")
            }
            let overrides = try? runner.run("/bin/launchctl", arguments: ["print-disabled", domain])
            if overrides?.stdout.contains("\"\(label)\" => disabled") ?? true {
                _ = try? runner.run("/bin/launchctl", arguments: ["enable", target])
            }
        }

        let document = LaunchdPlistDocument(
            label: label, program: nil, programArguments: programArguments, runAtLoad: false, keepAlive: false,
            workingDirectory: nil, environmentVariables: [:], standardOutPath: nil, standardErrorPath: nil,
            startInterval: nil, unmappedValues: [:]
        )
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        let plistURL = directory.appending(path: fileName(label))
        try LaunchdPlistCodec().encode(document).write(to: plistURL)
        return LaunchService(label: label, scope: .userAgent, plistPath: plistURL.path, document: document)
    }

    /// Polls the client until it reports `status`/`disabled` (5 s, 100 ms), then checks raw launchctl agrees.
    @discardableResult
    private func expect(
        _ service: LaunchService,
        _ status: ServiceRuntimeState.Status,
        disabled: Bool = false,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws -> ServiceRuntimeState {
        let deadline = Date().addingTimeInterval(5)
        var state = try currentState(service)
        while (state.status != status || state.isDisabled != disabled) && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.1)
            state = try currentState(service)
        }
        XCTAssertEqual(state.status, status, "status; raw output:\n\(state.rawOutput)", file: file, line: line)
        XCTAssertEqual(state.isDisabled, disabled, "isDisabled", file: file, line: line)

        let print = try runner.run("/bin/launchctl", arguments: ["print", "\(domain)/\(service.label)"])
        XCTAssertEqual(state.status == .stopped, print.status == 113, "stopped <=> print exit 113 (got \(print.status))", file: file, line: line)
        let runningLine = print.stdout.split(separator: "\n").contains { $0 == "\tstate = running" }
        XCTAssertEqual(state.status == .running, runningLine, "running <=> top-level state = running", file: file, line: line)
        let overrides = try runner.run("/bin/launchctl", arguments: ["print-disabled", domain])
        XCTAssertEqual(state.isDisabled, overrides.stdout.contains("\"\(service.label)\" => disabled"), "isDisabled <=> print-disabled", file: file, line: line)
        return state
    }

    private func currentState(_ service: LaunchService) throws -> ServiceRuntimeState {
        try client.status(for: service, disabledLabels: client.disabledLabels(scope: .userAgent))
    }
}

/// Forwards to `FileManager.default` and records where `trashItem` put each item, so teardown can remove it.
private final class TrashRecordingFileManager: FileManaging {
    private(set) var trashed: [URL] = []
    func contentsOfDirectory(atPath path: String) throws -> [String] { try FileManager.default.contentsOfDirectory(atPath: path) }
    func contents(atPath path: String) -> Data? { FileManager.default.contents(atPath: path) }
    func fileExists(atPath path: String) -> Bool { FileManager.default.fileExists(atPath: path) }
    func write(_ data: Data, toFile path: String) throws { try FileManager.default.write(data, toFile: path) }
    func trashItem(at url: URL) throws -> URL? {
        let result = try FileManager.default.trashItem(at: url)
        if let result { trashed.append(result) }
        return result
    }
}
