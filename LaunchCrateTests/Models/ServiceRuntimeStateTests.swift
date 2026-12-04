import XCTest
@testable import LaunchCrate

final class ServiceRuntimeStateTests: XCTestCase {
    func testStatusTitleForEachStatus() {
        XCTAssertEqual(ServiceRuntimeState(status: .running).statusTitle, "Running")
        XCTAssertEqual(ServiceRuntimeState(status: .idle, lastExitCode: 0).statusTitle, "Idle")
        XCTAssertEqual(ServiceRuntimeState(status: .stopped).statusTitle, "Stopped")
        XCTAssertEqual(ServiceRuntimeState(status: .failed).statusTitle, "Failed")
    }

    func testFailedTitleShowsExitCode() {
        XCTAssertEqual(ServiceRuntimeState(status: .failed, lastExitCode: 78).statusTitle, "Failed (exit 78)")
    }

    func testFailedTitleShowsSignal() {
        XCTAssertEqual(ServiceRuntimeState(status: .failed, lastTerminatingSignal: "Terminated: 15").statusTitle, "Failed (signal Terminated: 15)")
    }

    func testDisabledDoesNotChangeStatusTitle() {
        let state = ServiceRuntimeState(status: .idle, isDisabled: true)
        XCTAssertTrue(state.isDisabled)
        XCTAssertEqual(state.statusTitle, "Idle")
        XCTAssertEqual(ServiceRuntimeState(status: .stopped, isDisabled: true).statusTitle, "Stopped")
    }
}
