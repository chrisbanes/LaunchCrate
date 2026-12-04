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
        let diagnostics = DiagnosticsEngine(
            fileExists: { FileManager.default.fileExists(atPath: $0) },
            isExecutable: { FileManager.default.isExecutableFile(atPath: $0) }
        )
        let policy = PrivilegePolicy()
        let repository = LaunchdRepository(discovery: discovery, launchctl: launchctl, diagnostics: diagnostics, privilegePolicy: policy)
        let store = PreferencesStore()
        return AppModel(repository: repository, preferencesStore: store)
    }

    /// Reloads all records and selects `id` when present, else the previous selection, else the first record.
    func refresh(selecting id: String? = nil) async throws {
        let previous = selectedRecord?.id
        let records = try await repository.refreshServices()
        listViewModel.records = records
        selectRecord(records.first { $0.id == id } ?? records.first { $0.id == previous } ?? records.first)
        errorMessage = nil
    }

    func refreshReportingErrors() async {
        do {
            try await refresh()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Selects the new service, also when launchd failed after the plist was written.
    func createService(_ document: LaunchdPlistDocument) async throws {
        let id = LaunchService(label: document.label, scope: .userAgent, plistPath: "", document: document).id
        try await performThenRefresh(selecting: id) { _ = try repository.createUserService(document) }
    }

    func saveService(_ record: LaunchServiceRecord, document: LaunchdPlistDocument) async throws {
        try await performThenRefresh { try repository.saveUserService(record.service, document: document) }
    }

    func deleteService(_ record: LaunchServiceRecord) async throws {
        try await performThenRefresh { try repository.deleteUserService(record.service) }
    }

    /// Refreshes even after a partial failure, so the list matches disk and launchd, then rethrows
    /// the operation's error in preference to a refresh error.
    private func performThenRefresh(selecting id: String? = nil, _ operation: () throws -> Void) async throws {
        var failure: Error?
        do { try operation() } catch { failure = error }
        // A refresh failure after a successful operation still means the change reached disk.
        do { try await refresh(selecting: id) } catch { throw failure ?? PlistWrittenError(underlying: error) }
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
