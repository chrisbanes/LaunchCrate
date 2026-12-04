import XCTest
@testable import LaunchCrate

final class ActionFailureTests: XCTestCase {
    private let t = "gui/\(getuid())/com.example.x"

    func testNotFoundSummaryAndDetails() throws {
        let error = LaunchctlError(arguments: ["kickstart", t], exitCode: 113, stderr: try launchctlFixture("launchctl-kickstart-not-found"))
        let failure = ActionFailure(verb: "start", error: error)

        XCTAssertEqual(failure.summary, "Couldn't start: service not found in your session")
        XCTAssertEqual(failure.details, error)
        XCTAssertEqual(failure.details?.command, "launchctl kickstart \(t)")
    }

    func testKnownExitCodes() {
        let reasons: [Int32: String] = [
            1: "permission denied",
            150: "permission denied",
            5: "launchd reported an input/output error",
            37: "another operation is already in progress",
            119: "the service is disabled",
            125: "this domain doesn't support that action",
        ]
        for (code, reason) in reasons {
            let error = LaunchctlError(arguments: ["bootout", t], exitCode: code, stderr: "ignored")
            XCTAssertEqual(ActionFailure(verb: "stop", error: error).summary, "Couldn't stop: \(reason)", "exit \(code)")
        }
    }

    func testUnknownCodeUsesFirstStderrLine() {
        let withStderr = LaunchctlError(arguments: ["kickstart", "-k", t], exitCode: 42, stderr: "\nSomething odd\nmore\n")
        XCTAssertEqual(ActionFailure(verb: "restart", error: withStderr).summary, "Couldn't restart: Something odd")

        let empty = LaunchctlError(arguments: ["kickstart", "-k", t], exitCode: 42, stderr: "")
        XCTAssertEqual(ActionFailure(verb: "restart", error: empty).summary, "Couldn't restart: launchctl exited with code 42")
    }

    func testNonLaunchctlErrorHasNoDetails() {
        let failure = ActionFailure(verb: "start", error: ServiceInspectorViewModel.ActionError.controlUnavailable)

        XCTAssertEqual(failure.summary, "Couldn't start: Control actions are unavailable for this scope.")
        XCTAssertNil(failure.details)
    }

    func testPlistWrittenErrorUnwrapsLaunchctlDetails() {
        let error = LaunchctlError(arguments: ["bootstrap", "gui/1", "/tmp/x.plist"], exitCode: 5, stderr: "Bootstrap failed: 5")
        let failure = ActionFailure(verb: "save", error: PlistWrittenError(underlying: error))

        XCTAssertEqual(failure.summary, "Couldn't save: launchd reported an input/output error")
        XCTAssertEqual(failure.details, error)
    }
}
