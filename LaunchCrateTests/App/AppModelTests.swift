import XCTest
@testable import LaunchCrate

final class AppModelTests: XCTestCase {
    func testDefaultsSelectAllServicesAndHideAdvancedFields() {
        let model = AppModel()

        XCTAssertEqual(model.sidebarSelection, .allServices)
        XCTAssertFalse(model.preferences.showAdvancedFields)
    }
}
