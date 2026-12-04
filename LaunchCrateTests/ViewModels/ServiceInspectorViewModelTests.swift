import XCTest
@testable import LaunchCrate

final class ServiceInspectorViewModelTests: XCTestCase {
    func testWarningBannerAppearsWhenControlIsUnavailable() {
        let record = sampleRecord(label: "com.example.daemon", scope: .systemDaemon, status: .failed, canEdit: false, canControl: false)
        let model = ServiceInspectorViewModel(record: record)

        XCTAssertEqual(model.warningBanner, "Control actions are unavailable for this scope until privileged support is implemented.")
    }

    func testPerformThrowsWhenControlIsUnavailable() {
        let record = sampleRecord(label: "com.example.daemon", scope: .systemDaemon, status: .failed, canEdit: false, canControl: false)
        let model = ServiceInspectorViewModel(record: record)

        XCTAssertThrowsError(try model.perform(.start))
        XCTAssertThrowsError(try model.perform(.stop))
        XCTAssertThrowsError(try model.perform(.restart))
        XCTAssertThrowsError(try model.perform(.enable))
        XCTAssertThrowsError(try model.perform(.disable))
    }
}
