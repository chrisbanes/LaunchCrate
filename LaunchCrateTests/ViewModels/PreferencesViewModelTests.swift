import XCTest
@testable import LaunchCrate

final class PreferencesViewModelTests: XCTestCase {
    func testToggleAdvancedFieldsPersistsValue() {
        let store = InMemoryPreferencesStore()
        let model = PreferencesViewModel(store: store)

        model.showAdvancedFields = true
        model.save()

        XCTAssertTrue(store.savedPreferences?.showAdvancedFields == true)
    }
}
