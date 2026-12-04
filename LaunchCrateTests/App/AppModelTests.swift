import XCTest
@testable import LaunchCrate

final class AppModelTests: XCTestCase {
    private func mockRepository(services: [LaunchService] = []) -> LaunchdRepository {
        LaunchdRepository(
            discovery: .mock(services: services),
            launchctl: .mock(state: .init(isLoaded: true, isEnabled: true, lastExitCode: 0, rawOutput: "state = running\nlast exit code = 0\ndisabled = false\n", health: .healthy)),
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

    func testSaveUserServiceRejectsPathTraversal() throws {
        let repository = mockRepository()
        let document = mockDocument(label: "../evil")

        XCTAssertThrowsError(try repository.saveUserService(document: document))
    }
}
