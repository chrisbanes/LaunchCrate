import XCTest
@testable import LaunchCrate

final class ServicesListViewModelTests: XCTestCase {
    func testFailedFilterKeepsOnlyFailedRecords() {
        let records = [
            sampleRecord(label: "running", status: .running),
            sampleRecord(label: "idle", status: .idle),
            sampleRecord(label: "stopped", status: .stopped),
            sampleRecord(label: "failed", status: .failed),
        ]
        let model = ServicesListViewModel(records: records)

        model.sidebarSelection = .failed

        XCTAssertEqual(model.visibleRecords.map(\.label), ["failed"])
    }

    func testHealthSortOrdersRunningIdleStoppedFailed() {
        let records = [
            sampleRecord(label: "a", status: .failed),
            sampleRecord(label: "b", status: .stopped),
            sampleRecord(label: "c", status: .idle),
            sampleRecord(label: "d", status: .running),
        ]
        let model = ServicesListViewModel(records: records)

        model.sortMode = .health

        XCTAssertEqual(model.visibleRecords.map(\.runtime.status), [.running, .idle, .stopped, .failed])
    }
}
