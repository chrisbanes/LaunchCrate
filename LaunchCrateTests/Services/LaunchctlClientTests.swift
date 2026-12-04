import XCTest
@testable import LaunchCrate

final class LaunchctlClientTests: XCTestCase {
    private let label = "dev.launchcrate.test.fixture"

    private func userDomain(for label: String) -> String {
        "gui/\(getuid())/\(label)"
    }

    private func service(_ label: String = "dev.launchcrate.test.fixture", scope: ServiceScope = .userAgent) -> LaunchService {
        LaunchService(label: label, scope: scope, plistPath: "/tmp/\(label).plist", document: mockDocument(label: label))
    }

    private func status(printFixture: String, exitCode: Int32 = 0, disabledLabels: Set<String> = []) throws -> ServiceRuntimeState {
        let runner = FixtureProcessRunner(printFixture: (printFixture, exitCode))
        return try LaunchctlClient(processRunner: runner).status(for: service(), disabledLabels: disabledLabels)
    }

    // Captured with `print` exit 0.
    func testRunningFixtureIsRunning() throws {
        let runtime = try status(printFixture: "launchctl-print-running")

        // The fixture also has nested coalition blocks reporting `active`; only the top-level state line counts.
        XCTAssertEqual(runtime.status, .running)
        XCTAssertTrue(runtime.isLoaded)
        XCTAssertFalse(runtime.isDisabled)
        XCTAssertNil(runtime.lastExitCode)
        XCTAssertEqual(runtime.rawOutput, try launchctlFixture("launchctl-print-running"))
    }

    // Captured with `print` exit 0.
    func testCleanExitIsIdleAndLoaded() throws {
        let runtime = try status(printFixture: "launchctl-print-idle-exit0")

        XCTAssertEqual(runtime.status, .idle)
        XCTAssertTrue(runtime.isLoaded)
        XCTAssertEqual(runtime.lastExitCode, 0)
        XCTAssertNil(runtime.lastTerminatingSignal)
    }

    // Captured with `print` exit 0.
    func testNeverExitedIsIdle() throws {
        let runtime = try status(printFixture: "launchctl-print-never-exited")

        XCTAssertEqual(runtime.status, .idle)
        XCTAssertTrue(runtime.isLoaded)
        XCTAssertNil(runtime.lastExitCode)
    }

    // Captured with `print` exit 0.
    func testExitCodeOneIsFailed() throws {
        let runtime = try status(printFixture: "launchctl-print-failed-exit1")

        XCTAssertEqual(runtime.status, .failed)
        XCTAssertEqual(runtime.lastExitCode, 1)
    }

    // Captured with `print` exit 0; prints `78: EX_CONFIG`.
    func testExitCodeSeventyEightIsFailed() throws {
        let runtime = try status(printFixture: "launchctl-print-failed-exit78")

        XCTAssertEqual(runtime.status, .failed)
        XCTAssertEqual(runtime.lastExitCode, 78)
    }

    // Captured with `print` exit 0.
    func testTerminatingSignalIsFailed() throws {
        let runtime = try status(printFixture: "launchctl-print-signal")

        XCTAssertEqual(runtime.status, .failed)
        XCTAssertNotNil(runtime.lastTerminatingSignal)
        XCTAssertNil(runtime.lastExitCode)
    }

    // Captured with `print` exit 113.
    func testNotFoundIsStoppedWithStderrOutput() throws {
        let runtime = try status(printFixture: "launchctl-print-not-found", exitCode: 113)

        XCTAssertEqual(runtime.status, .stopped)
        XCTAssertFalse(runtime.isLoaded)
        XCTAssertEqual(runtime.rawOutput, try launchctlFixture("launchctl-print-not-found"))
    }

    func testPrintWithOtherNonZeroExitThrows() throws {
        XCTAssertThrowsError(try status(printFixture: "launchctl-print-not-found", exitCode: 1)) { error in
            let error = error as? LaunchctlError
            XCTAssertEqual(error?.exitCode, 1)
            XCTAssertEqual(error?.arguments, ["print", self.userDomain(for: self.label)])
        }
    }

    // Captured with `print-disabled` exit 0.
    func testDisabledLabelsParsesOnlyDisabledEntries() throws {
        let runner = FixtureProcessRunner()
        let client = LaunchctlClient(processRunner: runner)

        let labels = try client.disabledLabels(scope: .userAgent)

        XCTAssertEqual(labels, ["dev.launchcrate.test.fixture"])
        XCTAssertEqual(runner.calls, [["print-disabled", "gui/\(getuid())"]])
        XCTAssertTrue(try client.status(for: service(), disabledLabels: labels).isDisabled)
        XCTAssertFalse(try client.status(for: service("dev.launchcrate.test.fixture2"), disabledLabels: labels).isDisabled)
    }

    func testSystemDaemonUsesSystemDomain() throws {
        let runner = FixtureProcessRunner()
        let client = LaunchctlClient(processRunner: runner)

        _ = try client.status(for: service("com.example.daemon", scope: .systemDaemon), disabledLabels: [])
        _ = try client.disabledLabels(scope: .systemDaemon)

        XCTAssertEqual(runner.calls, [["print", "system/com.example.daemon"], ["print-disabled", "system"]])
    }

    private var target: String { userDomain(for: label) }
    private var bootstrapCall: [String] { ["bootstrap", "gui/\(getuid())", "/tmp/\(label).plist"] }

    // Captured exit codes: not-found `print` 113, idle-exit0 `print` 0.
    private func actionRunner(loaded: Bool) -> FixtureProcessRunner {
        FixtureProcessRunner(printFixture: loaded ? ("launchctl-print-idle-exit0", 0) : ("launchctl-print-not-found", 113))
    }

    func testStartWhenStoppedBootstrapsThenKickstarts() throws {
        let runner = actionRunner(loaded: false)

        try LaunchctlClient(processRunner: runner).start(service())

        XCTAssertEqual(runner.calls, [["print", target], bootstrapCall, ["kickstart", target]])
    }

    func testStartWhenLoadedOnlyKickstarts() throws {
        let runner = actionRunner(loaded: true)

        try LaunchctlClient(processRunner: runner).start(service())

        XCTAssertEqual(runner.calls, [["print", target], ["kickstart", target]])
    }

    func testStopBootsOut() throws {
        let runner = actionRunner(loaded: true)

        try LaunchctlClient(processRunner: runner).stop(service())

        XCTAssertEqual(runner.calls, [["bootout", target]])
    }

    func testDisableWhenLoadedBootsOut() throws {
        let runner = actionRunner(loaded: true)

        try LaunchctlClient(processRunner: runner).disable(service())

        XCTAssertEqual(runner.calls, [["disable", target], ["print", target], ["bootout", target]])
    }

    func testDisableWhenStoppedSkipsBootout() throws {
        let runner = actionRunner(loaded: false)

        try LaunchctlClient(processRunner: runner).disable(service())

        XCTAssertEqual(runner.calls, [["disable", target], ["print", target]])
    }

    func testEnableWhenStoppedBootstraps() throws {
        let runner = actionRunner(loaded: false)

        try LaunchctlClient(processRunner: runner).enable(service())

        XCTAssertEqual(runner.calls, [["enable", target], ["print", target], bootstrapCall])
    }

    func testEnableWhenLoadedSkipsBootstrap() throws {
        let runner = actionRunner(loaded: true)

        try LaunchctlClient(processRunner: runner).enable(service())

        XCTAssertEqual(runner.calls, [["enable", target], ["print", target]])
    }

    func testRestartKickstartsWithKill() throws {
        let runner = actionRunner(loaded: true)

        try LaunchctlClient(processRunner: runner).restart(service())

        XCTAssertEqual(runner.calls, [["kickstart", "-k", target]])
    }

    // Captured `kickstart` of an unknown label: exit 113.
    func testFailingKickstartThrowsLaunchctlErrorWithCommandCodeAndStderr() throws {
        let stderr = try launchctlFixture("launchctl-kickstart-not-found")
        let runner = actionRunner(loaded: true)
        runner.subcommandOutputs["kickstart"] = ProcessOutput(status: 113, stdout: "", stderr: stderr)

        XCTAssertThrowsError(try LaunchctlClient(processRunner: runner).start(service())) { error in
            XCTAssertEqual(error as? LaunchctlError, LaunchctlError(arguments: ["kickstart", self.target], exitCode: 113, stderr: stderr))
            let message = error.localizedDescription
            XCTAssertTrue(message.contains("launchctl kickstart \(self.target)"), message)
            XCTAssertTrue(message.contains("113"), message)
            XCTAssertTrue(message.contains(stderr.trimmingCharacters(in: .whitespacesAndNewlines)), message)
        }
    }

    func testPrivilegePolicyBlocksMutatingSystemScopes() {
        let policy = PrivilegePolicy()

        XCTAssertTrue(policy.canEdit(scope: .userAgent))
        XCTAssertFalse(policy.canEdit(scope: .localAgent))
        XCTAssertFalse(policy.canControl(scope: .systemDaemon))
    }

    func testPrivilegePolicyAllowsUserControl() {
        let policy = PrivilegePolicy()

        XCTAssertTrue(policy.canControl(scope: .userAgent))
    }
}
