import XCTest
@testable import LaunchCrate

final class ServiceEditorViewModelTests: XCTestCase {
    func testValidationRequiresLabelAndExecutable() {
        let model = ServiceEditorViewModel(record: nil, privilegePolicy: PrivilegePolicy())

        model.label = ""
        model.program = ""

        XCTAssertEqual(model.validationMessage, "Label and executable path are required.")
        XCTAssertFalse(model.canSave)
    }

    func testSystemScopeShowsReadOnlyWarning() {
        let model = ServiceEditorViewModel(record: sampleRecord(label: "com.example.system", scope: .systemDaemon, canEdit: false), privilegePolicy: PrivilegePolicy())

        XCTAssertEqual(model.scopeWarning, "System services are read-only until privileged support is implemented.")
    }
}
