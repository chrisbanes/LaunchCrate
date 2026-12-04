import XCTest
@testable import LaunchCrate

/// Drives throwaway `dev.launchcrate.test.<hex>` agents through real launchd.
/// Opt-in only: `TEST_RUNNER_LAUNCHCRATE_LIVE_TESTS=1 xcodebuild test ...`. CI never sets it.
final class LaunchdLifecycleLiveTests: XCTestCase {
    private let runner = ProcessRunner()
    private lazy var client = LaunchctlClient(processRunner: runner)
    private let domain = "gui/\(getuid())"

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

    /// Writes the agent's plist to a fresh temp dir. Teardown is registered before any launchctl call.
    private func makeAgent(programArguments: [String]) throws -> LaunchService {
        let label = String(format: "dev.launchcrate.test.%08x", UInt32.random(in: .min ... .max))
        let directory = FileManager.default.temporaryDirectory.appending(path: label)
        let target = "\(domain)/\(label)"
        addTeardownBlock { [runner] in
            _ = try? runner.run("/bin/launchctl", arguments: ["bootout", target])
            try? FileManager.default.removeItem(at: directory)
            _ = try? runner.run("/bin/launchctl", arguments: ["enable", target])
        }

        let document = LaunchdPlistDocument(
            label: label, program: nil, programArguments: programArguments, runAtLoad: false, keepAlive: false,
            workingDirectory: nil, environmentVariables: [:], standardOutPath: nil, standardErrorPath: nil,
            startInterval: nil, unmappedValues: [:]
        )
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        let plistURL = directory.appending(path: "\(label).plist")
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
