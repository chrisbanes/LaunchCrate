import XCTest
@testable import LaunchCrate

final class ExitStatusMeaningTests: XCTestCase {
    func testSysexitsCodesAreNamed() {
        for code in 64...78 {
            XCTAssertTrue(ExitStatusMeaning.describe(exitCode: code)?.hasPrefix("EX_") == true, "code \(code)")
        }
        XCTAssertEqual(ExitStatusMeaning.describe(exitCode: 78), "EX_CONFIG: configuration error")
        XCTAssertEqual(ExitStatusMeaning.describe(exitCode: 64), "EX_USAGE: command line usage error")
    }

    func testShellExitCodes() {
        XCTAssertEqual(ExitStatusMeaning.describe(exitCode: 126), "command found but not executable")
        XCTAssertEqual(ExitStatusMeaning.describe(exitCode: 127), "command not found")
    }

    func testSignalExitCodes() {
        XCTAssertEqual(ExitStatusMeaning.describe(exitCode: 137), "killed by signal SIGKILL")
        XCTAssertEqual(ExitStatusMeaning.describe(exitCode: 143), "killed by signal SIGTERM")
        XCTAssertEqual(ExitStatusMeaning.describe(exitCode: 159), "killed by signal SIGUSR2")
    }

    func testUnknownExitCodesHaveNoMeaning() {
        XCTAssertNil(ExitStatusMeaning.describe(exitCode: 0))
        XCTAssertNil(ExitStatusMeaning.describe(exitCode: 1))
        XCTAssertNil(ExitStatusMeaning.describe(exitCode: 200))
    }

    func testTerminatingSignal() {
        XCTAssertEqual(ExitStatusMeaning.describe(terminatingSignal: "Terminated: 15"), "SIGTERM (Terminated: 15)")
        XCTAssertEqual(ExitStatusMeaning.describe(terminatingSignal: "weird"), "weird")
    }
}
