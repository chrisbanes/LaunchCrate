import XCTest
@testable import LaunchCrate

final class AppModelTests: XCTestCase {
    private func mockRepository(services: [LaunchService] = []) -> LaunchdRepository {
        LaunchdRepository(
            discovery: .mock(services: services),
            launchctl: LaunchctlClient(processRunner: FixtureProcessRunner()),
            diagnostics: DiagnosticsEngine(fileExists: { _ in true }),
            privilegePolicy: PrivilegePolicy()
        )
    }

    func testDefaultsSelectAllServicesAndHideAdvancedFields() {
        let model = AppModel(repository: mockRepository(), preferencesStore: InMemoryPreferencesStore())

        XCTAssertEqual(model.sidebarSelection, .allServices)
        XCTAssertFalse(model.preferences.showAdvancedFields)
    }

    func testRefreshPreservesSelectedRecord() async throws {
        let services = mockServices(["com.example.keep", "com.example.other"])
        let model = AppModel(repository: mockRepository(services: services), preferencesStore: InMemoryPreferencesStore())

        try await model.refresh()
        XCTAssertEqual(model.listViewModel.records.count, 2)

        let secondRecord = model.listViewModel.records[1]
        model.selectRecord(secondRecord)

        try await model.refresh()

        XCTAssertEqual(model.selectedRecord?.id, secondRecord.id)
    }

    func testCreateRejectsPathTraversal() {
        XCTAssertThrowsError(try mockRepository().createUserService(mockDocument(label: "../evil"))) {
            XCTAssertEqual($0 as? ServiceLifecycleError, .invalidLabel("../evil"))
        }
    }
}
