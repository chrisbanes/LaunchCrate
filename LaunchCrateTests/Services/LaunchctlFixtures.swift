import XCTest
@testable import LaunchCrate

/// Loads a captured `launchctl` output fixture from `Fixtures/Launchctl` (flattened into the test bundle).
func launchctlFixture(_ name: String) throws -> String {
    let url = try XCTUnwrap(Bundle(for: FixtureProcessRunner.self).url(forResource: name, withExtension: "txt"), "Missing fixture \(name).txt")
    return try String(contentsOf: url, encoding: .utf8)
}

/// Answers launchctl calls from captured fixtures and records each call's arguments.
final class FixtureProcessRunner: ProcessRunning {
    /// `print` fixture and its captured exit status; non-zero statuses return the fixture as stderr.
    var printFixture: (name: String, status: Int32)
    var printDisabledFixture: String
    /// Output for a specific subcommand, such as `kickstart`, before falling back to `otherOutput`.
    var subcommandOutputs: [String: ProcessOutput] = [:]
    /// Output for every other subcommand.
    var otherOutput: ProcessOutput
    private(set) var calls: [[String]] = []
    /// `Thread.isMainThread` at each call, parallel to `calls`.
    private(set) var onMainThread: [Bool] = []

    init(
        printFixture: (name: String, status: Int32) = ("launchctl-print-running", 0),
        printDisabledFixture: String = "launchctl-print-disabled",
        otherOutput: ProcessOutput = ProcessOutput(status: 0, stdout: "", stderr: "")
    ) {
        self.printFixture = printFixture
        self.printDisabledFixture = printDisabledFixture
        self.otherOutput = otherOutput
    }

    func run(_ executable: String, arguments: [String]) throws -> ProcessOutput {
        XCTAssertEqual(executable, "/bin/launchctl")
        calls.append(arguments)
        onMainThread.append(Thread.isMainThread)
        switch arguments.first {
        case "print":
            let text = try launchctlFixture(printFixture.name)
            return printFixture.status == 0
                ? ProcessOutput(status: 0, stdout: text, stderr: "")
                : ProcessOutput(status: printFixture.status, stdout: "", stderr: text)
        case "print-disabled":
            if let output = subcommandOutputs["print-disabled"] { return output }
            return ProcessOutput(status: 0, stdout: try launchctlFixture(printDisabledFixture), stderr: "")
        default:
            return arguments.first.flatMap { subcommandOutputs[$0] } ?? otherOutput
        }
    }
}
