import Foundation
import Observation

@Observable
final class AppModel {
    enum SidebarSelection: Hashable {
        case allServices
        case userAgents
        case localAgents
        case systemDaemons
        case failed
        case preferences
    }

    let repository: LaunchdRepository
    let preferencesStore: PreferencesStoring
    var sidebarSelection: SidebarSelection = .allServices
    var preferences: AppPreferences
    var listViewModel = ServicesListViewModel()
    var selectedRecord: LaunchServiceRecord?
    var inspectorViewModel: ServiceInspectorViewModel?
    var errorMessage: String?

    init(repository: LaunchdRepository, preferencesStore: PreferencesStoring) {
        self.repository = repository
        self.preferencesStore = preferencesStore
        self.preferences = preferencesStore.load()
    }

    static func production() -> AppModel {
        let discovery = ServiceDiscovery(fileManager: FileManager.default, codec: LaunchdPlistCodec())
        let launchctl = LaunchctlClient(processRunner: ProcessRunner())
        let diagnostics = DiagnosticsEngine(fileExists: { FileManager.default.fileExists(atPath: $0) })
        let policy = PrivilegePolicy()
        let repository = LaunchdRepository(discovery: discovery, launchctl: launchctl, diagnostics: diagnostics, privilegePolicy: policy)
        let store = PreferencesStore()
        return AppModel(repository: repository, preferencesStore: store)
    }

    /// Reloads all records and selects `id`, else the previous selection, else the first record.
    func refresh(selecting id: String? = nil) async throws {
        let selection = id ?? selectedRecord?.id
        let records = try await repository.refreshServices()
        listViewModel.records = records
        selectedRecord = records.first(where: { $0.id == selection }) ?? records.first
        inspectorViewModel = selectedRecord.map { ServiceInspectorViewModel(record: $0, launchctl: repository.launchctl) }
        errorMessage = nil
    }

    func refreshReportingErrors() async {
        do {
            try await refresh()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func createService(_ document: LaunchdPlistDocument) async throws {
        try await performThenRefresh { try repository.createUserService(document).id }
    }

    func saveService(_ record: LaunchServiceRecord, document: LaunchdPlistDocument) async throws {
        try await performThenRefresh { try repository.saveUserService(record.service, document: document); return nil }
    }

    func deleteService(_ record: LaunchServiceRecord) async throws {
        try await performThenRefresh { try repository.deleteUserService(record.service); return nil }
    }

    /// Refreshes even after a partial failure, so the list matches disk and launchd, then rethrows.
    /// `operation` returns the id to select, or nil to keep the current selection.
    private func performThenRefresh(_ operation: () throws -> String?) async throws {
        var selection: String?
        var failure: Error?
        do { selection = try operation() } catch { failure = error }
        try await refresh(selecting: selection)
        if let failure { throw failure }
    }

    func selectRecord(_ record: LaunchServiceRecord?) {
        selectedRecord = record
        inspectorViewModel = record.map { ServiceInspectorViewModel(record: $0, launchctl: repository.launchctl) }
    }

    func savePreferences() {
        preferencesStore.save(preferences)
    }
}
