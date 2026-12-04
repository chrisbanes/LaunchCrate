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

    func testEnableInvokesCorrectSubcommand() throws {
        let runner = FixtureProcessRunner()
        let client = LaunchctlClient(processRunner: runner)

        try client.enable(label: "com.example.test", scope: .userAgent)

        XCTAssertEqual(runner.calls, [["enable", userDomain(for: "com.example.test")]])
    }

    func testDisableInvokesCorrectSubcommand() throws {
        let runner = FixtureProcessRunner()
        let client = LaunchctlClient(processRunner: runner)

        try client.disable(label: "com.example.test", scope: .userAgent)

        XCTAssertEqual(runner.calls, [["disable", userDomain(for: "com.example.test")]])
    }

    func testStartInvokesKickstart() throws {
        let runner = FixtureProcessRunner()
        let client = LaunchctlClient(processRunner: runner)

        try client.start(label: "com.example.test", scope: .userAgent)

        XCTAssertEqual(runner.calls, [["kickstart", "-k", userDomain(for: "com.example.test")]])
    }

    func testStopInvokesBootout() throws {
        let runner = FixtureProcessRunner()
        let client = LaunchctlClient(processRunner: runner)

        try client.stop(label: "com.example.test", scope: .userAgent)

        XCTAssertEqual(runner.calls, [["bootout", userDomain(for: "com.example.test")]])
    }

    func testRestartInvokesStopThenStart() throws {
        let runner = FixtureProcessRunner()
        let client = LaunchctlClient(processRunner: runner)

        try client.restart(label: "com.example.test", scope: .userAgent)

        XCTAssertEqual(runner.calls, [
            ["bootout", userDomain(for: "com.example.test")],
            ["kickstart", "-k", userDomain(for: "com.example.test")],
        ])
    }

    func testMutationMethodsUseSystemDomainForSystemDaemon() throws {
        let runner = FixtureProcessRunner()
        let client = LaunchctlClient(processRunner: runner)

        try client.enable(label: "com.example.daemon", scope: .systemDaemon)

        XCTAssertEqual(runner.calls, [["enable", "system/com.example.daemon"]])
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
