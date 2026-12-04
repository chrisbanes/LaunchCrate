import XCTest
@testable import LaunchCrate

final class StubProcessRunner: ProcessRunning {
    var capturedCalls: [(executable: String, arguments: [String])] = []
    let outputs: [[String]: ProcessOutput]
    let returnDefaultWhenMissing: Bool

    init(outputs: [[String]: ProcessOutput], returnDefaultWhenMissing: Bool = false) {
        self.outputs = outputs
        self.returnDefaultWhenMissing = returnDefaultWhenMissing
    }

    func run(_ executable: String, arguments: [String]) throws -> ProcessOutput {
        capturedCalls.append((executable, arguments))
        let key = [executable] + arguments
        if let output = outputs[key] {
            return output
        }
        if returnDefaultWhenMissing {
            return ProcessOutput(status: 0, stdout: "", stderr: "")
        }
        throw NSError(domain: "StubProcessRunner", code: 1, userInfo: [NSLocalizedDescriptionKey: "No stubbed output for \(executable) \(arguments.joined(separator: " "))"])
    }
}

final class LaunchctlClientTests: XCTestCase {
    private func userDomain(for label: String) -> String {
        "gui/\(getuid())/\(label)"
    }

    func testStatusMapsRunningOutput() throws {
        let label = "com.example.user"
        let runner = StubProcessRunner(outputs: [
            ["/bin/launchctl", "print", userDomain(for: label)]: ProcessOutput(
                status: 0,
                stdout: "state = running\nlast exit code = 0\ndisabled = false\n",
                stderr: ""
            )
        ])

        let state = try LaunchctlClient(processRunner: runner).status(for: label, scope: .userAgent)

        XCTAssertEqual(state.health, .healthy)
        XCTAssertTrue(state.isLoaded)
        XCTAssertTrue(state.isEnabled)
        XCTAssertEqual(state.lastExitCode, 0)
    }

    func testStatusMapsFailedOutput() throws {
        let label = "com.example.broken"
        let runner = StubProcessRunner(outputs: [
            ["/bin/launchctl", "print", userDomain(for: label)]: ProcessOutput(
                status: 0,
                stdout: "state = failed\nlast exit code = 78\ndisabled = false\n",
                stderr: ""
            )
        ])

        let state = try LaunchctlClient(processRunner: runner).status(for: label, scope: .userAgent)

        XCTAssertEqual(state.health, .failed)
        XCTAssertEqual(state.lastExitCode, 78)
    }

    func testStatusMapsWaitingOutput() throws {
        let label = "com.example.idle"
        let runner = StubProcessRunner(outputs: [
            ["/bin/launchctl", "print", userDomain(for: label)]: ProcessOutput(
                status: 0,
                stdout: "state = waiting\nlast exit code = 0\ndisabled = false\n",
                stderr: ""
            )
        ])

        let state = try LaunchctlClient(processRunner: runner).status(for: label, scope: .userAgent)

        XCTAssertTrue(state.isLoaded)
        XCTAssertEqual(state.health, .healthy)
    }

    func testStatusUnknownState() throws {
        let label = "com.example.unknown"
        let runner = StubProcessRunner(outputs: [
            ["/bin/launchctl", "print", userDomain(for: label)]: ProcessOutput(
                status: 0,
                stdout: "state = suspended\n",
                stderr: ""
            )
        ])

        let state = try LaunchctlClient(processRunner: runner).status(for: label, scope: .userAgent)

        XCTAssertFalse(state.isLoaded)
        XCTAssertEqual(state.health, .unknown)
    }

    func testSystemDaemonDomain() throws {
        let runner = StubProcessRunner(outputs: [
            ["/bin/launchctl", "print", "system/com.example.daemon"]: ProcessOutput(
                status: 0,
                stdout: "state = running\nlast exit code = 0\ndisabled = false\n",
                stderr: ""
            )
        ])

        let state = try LaunchctlClient(processRunner: runner).status(for: "com.example.daemon", scope: .systemDaemon)

        XCTAssertTrue(state.isLoaded)
        XCTAssertEqual(state.health, .healthy)
    }

    func testStatusParsesDisabledAsNotEnabled() throws {
        let label = "com.example.disabled"
        let runner = StubProcessRunner(outputs: [
            ["/bin/launchctl", "print", userDomain(for: label)]: ProcessOutput(
                status: 0,
                stdout: "state = waiting\nlast exit code = 0\ndisabled = true\n",
                stderr: ""
            )
        ])

        let state = try LaunchctlClient(processRunner: runner).status(for: label, scope: .userAgent)

        XCTAssertFalse(state.isEnabled)
    }

    func testEnableInvokesCorrectSubcommand() throws {
        let runner = StubProcessRunner(outputs: [:], returnDefaultWhenMissing: true)
        let client = LaunchctlClient(processRunner: runner)

        try client.enable(label: "com.example.test", scope: .userAgent)

        XCTAssertEqual(runner.capturedCalls.count, 1)
        XCTAssertEqual(runner.capturedCalls[0].executable, "/bin/launchctl")
        XCTAssertEqual(runner.capturedCalls[0].arguments, ["enable", userDomain(for: "com.example.test")])
    }

    func testDisableInvokesCorrectSubcommand() throws {
        let runner = StubProcessRunner(outputs: [:], returnDefaultWhenMissing: true)
        let client = LaunchctlClient(processRunner: runner)

        try client.disable(label: "com.example.test", scope: .userAgent)

        XCTAssertEqual(runner.capturedCalls.count, 1)
        XCTAssertEqual(runner.capturedCalls[0].executable, "/bin/launchctl")
        XCTAssertEqual(runner.capturedCalls[0].arguments, ["disable", userDomain(for: "com.example.test")])
    }

    func testStartInvokesKickstart() throws {
        let runner = StubProcessRunner(outputs: [:], returnDefaultWhenMissing: true)
        let client = LaunchctlClient(processRunner: runner)

        try client.start(label: "com.example.test", scope: .userAgent)

        XCTAssertEqual(runner.capturedCalls.count, 1)
        XCTAssertEqual(runner.capturedCalls[0].executable, "/bin/launchctl")
        XCTAssertEqual(runner.capturedCalls[0].arguments, ["kickstart", "-k", userDomain(for: "com.example.test")])
    }

    func testStopInvokesBootout() throws {
        let runner = StubProcessRunner(outputs: [:], returnDefaultWhenMissing: true)
        let client = LaunchctlClient(processRunner: runner)

        try client.stop(label: "com.example.test", scope: .userAgent)

        XCTAssertEqual(runner.capturedCalls.count, 1)
        XCTAssertEqual(runner.capturedCalls[0].executable, "/bin/launchctl")
        XCTAssertEqual(runner.capturedCalls[0].arguments, ["bootout", userDomain(for: "com.example.test")])
    }

    func testRestartInvokesStopThenStart() throws {
        let runner = StubProcessRunner(outputs: [:], returnDefaultWhenMissing: true)
        let client = LaunchctlClient(processRunner: runner)

        try client.restart(label: "com.example.test", scope: .userAgent)

        XCTAssertEqual(runner.capturedCalls.count, 2)
        XCTAssertEqual(runner.capturedCalls[0].arguments, ["bootout", userDomain(for: "com.example.test")])
        XCTAssertEqual(runner.capturedCalls[1].arguments, ["kickstart", "-k", userDomain(for: "com.example.test")])
    }

    func testMutationMethodsUseSystemDomainForSystemDaemon() throws {
        let runner = StubProcessRunner(outputs: [:], returnDefaultWhenMissing: true)
        let client = LaunchctlClient(processRunner: runner)

        try client.enable(label: "com.example.daemon", scope: .systemDaemon)

        XCTAssertEqual(runner.capturedCalls[0].arguments, ["enable", "system/com.example.daemon"])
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

    func testLoadedWithNonZeroExitCodeReportsHealthy() throws {
        let label = "com.example.crashing"
        let runner = StubProcessRunner(outputs: [
            ["/bin/launchctl", "print", userDomain(for: label)]: ProcessOutput(
                status: 0,
                stdout: "state = running\nlast exit code = 78\ndisabled = false\n",
                stderr: ""
            )
        ])

        let state = try LaunchctlClient(processRunner: runner).status(for: label, scope: .userAgent)

        XCTAssertTrue(state.isLoaded)
        XCTAssertEqual(state.health, .healthy)
        XCTAssertEqual(state.lastExitCode, 78)
    }

    func testStatusParsesStdoutOnly() throws {
        let label = "com.example.stderr"
        let runner = StubProcessRunner(outputs: [
            ["/bin/launchctl", "print", userDomain(for: label)]: ProcessOutput(
                status: 0,
                stdout: "state = waiting\nlast exit code = 0\ndisabled = false\n",
                stderr: "warning: some stderr noise\n"
            )
        ])

        let state = try LaunchctlClient(processRunner: runner).status(for: label, scope: .userAgent)

        XCTAssertTrue(state.isLoaded)
        XCTAssertTrue(state.isEnabled)
        XCTAssertEqual(state.health, .healthy)
    }
}
