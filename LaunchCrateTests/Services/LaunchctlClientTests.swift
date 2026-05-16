import XCTest
@testable import LaunchCrate

final class StubProcessRunner: ProcessRunning {
    let outputs: [[String]: ProcessOutput]

    init(outputs: [[String]: ProcessOutput]) {
        self.outputs = outputs
    }

    func run(_ executable: String, arguments: [String]) throws -> ProcessOutput {
        let key = [executable] + arguments
        guard let output = outputs[key] else {
            throw NSError(domain: "StubProcessRunner", code: 1, userInfo: [NSLocalizedDescriptionKey: "No stubbed output for \(executable) \(arguments.joined(separator: " "))"])
        }
        return output
    }
}

final class LaunchctlClientTests: XCTestCase {
    func testStatusMapsRunningOutput() throws {
        let runner = StubProcessRunner(outputs: [
            ["/bin/launchctl", "print", "gui/501/com.example.user"]: ProcessOutput(
                status: 0,
                stdout: "state = running\nlast exit code = 0\n",
                stderr: ""
            )
        ])

        let state = try LaunchctlClient(processRunner: runner).status(for: "com.example.user", scope: .userAgent)

        XCTAssertEqual(state.health, .healthy)
        XCTAssertTrue(state.isLoaded)
        XCTAssertEqual(state.lastExitCode, 0)
    }

    func testStatusMapsFailedOutput() throws {
        let runner = StubProcessRunner(outputs: [
            ["/bin/launchctl", "print", "gui/501/com.example.broken"]: ProcessOutput(
                status: 0,
                stdout: "state = failed\nlast exit code = 78\n",
                stderr: ""
            )
        ])

        let state = try LaunchctlClient(processRunner: runner).status(for: "com.example.broken", scope: .userAgent)

        XCTAssertEqual(state.health, .failed)
        XCTAssertEqual(state.lastExitCode, 78)
    }

    func testStatusMapsWaitingOutput() throws {
        let runner = StubProcessRunner(outputs: [
            ["/bin/launchctl", "print", "gui/501/com.example.idle"]: ProcessOutput(
                status: 0,
                stdout: "state = waiting\nlast exit code = 0\n",
                stderr: ""
            )
        ])

        let state = try LaunchctlClient(processRunner: runner).status(for: "com.example.idle", scope: .userAgent)

        XCTAssertTrue(state.isLoaded)
        XCTAssertEqual(state.health, .healthy)
    }

    func testStatusUnknownState() throws {
        let runner = StubProcessRunner(outputs: [
            ["/bin/launchctl", "print", "gui/501/com.example.unknown"]: ProcessOutput(
                status: 0,
                stdout: "state = suspended\n",
                stderr: ""
            )
        ])

        let state = try LaunchctlClient(processRunner: runner).status(for: "com.example.unknown", scope: .userAgent)

        XCTAssertFalse(state.isLoaded)
        XCTAssertEqual(state.health, .unknown)
    }

    func testSystemDaemonDomain() throws {
        let runner = StubProcessRunner(outputs: [
            ["/bin/launchctl", "print", "system/com.example.daemon"]: ProcessOutput(
                status: 0,
                stdout: "state = running\nlast exit code = 0\n",
                stderr: ""
            )
        ])

        let state = try LaunchctlClient(processRunner: runner).status(for: "com.example.daemon", scope: .systemDaemon)

        XCTAssertTrue(state.isLoaded)
        XCTAssertEqual(state.health, .healthy)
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
