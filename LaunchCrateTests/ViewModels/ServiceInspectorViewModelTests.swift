import XCTest
@testable import LaunchCrate

final class ServiceInspectorViewModelTests: XCTestCase {
    func testWarningBannerAppearsWhenControlIsUnavailable() {
        let record = sampleRecord(label: "com.example.daemon", scope: .systemDaemon, health: .failed, canEdit: false, canControl: false)
        let model = ServiceInspectorViewModel(record: record)

        XCTAssertEqual(model.warningBanner, "Control actions are unavailable for this scope until privileged support is implemented.")
    }

    func testPerformDoesNothingWhenControlIsUnavailable() {
        let record = sampleRecord(label: "com.example.daemon", scope: .systemDaemon, health: .failed, canEdit: false, canControl: false)
        let model = ServiceInspectorViewModel(record: record)

        XCTAssertNoThrow(try model.perform(.start))
        XCTAssertNoThrow(try model.perform(.stop))
        XCTAssertNoThrow(try model.perform(.restart))
        XCTAssertNoThrow(try model.perform(.enable))
        XCTAssertNoThrow(try model.perform(.disable))
    }
}
