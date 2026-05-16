import XCTest
@testable import LaunchCrate

final class AppModelTests: XCTestCase {
    func testDefaultsSelectAllServicesAndHideAdvancedFields() {
        let repository = LaunchdRepository(
            discovery: .mock(services: []),
            launchctl: .mock(state: .init(isLoaded: false, isEnabled: false, lastExitCode: nil, rawOutput: "", health: .unknown)),
            diagnostics: DiagnosticsEngine(fileExists: { _ in false }),
            privilegePolicy: PrivilegePolicy()
        )
        let store = InMemoryPreferencesStore()
        let model = AppModel(repository: repository, preferencesStore: store)

        XCTAssertEqual(model.sidebarSelection, .allServices)
        XCTAssertFalse(model.preferences.showAdvancedFields)
    }
}
