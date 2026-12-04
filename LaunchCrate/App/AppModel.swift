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

    func refresh() async throws {
        let previousSelection = selectedRecord?.id
        let records = try await repository.refreshServices()
        listViewModel.records = records
        selectedRecord = records.first(where: { $0.id == previousSelection }) ?? records.first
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

    func selectRecord(_ record: LaunchServiceRecord?) {
        selectedRecord = record
        inspectorViewModel = record.map { ServiceInspectorViewModel(record: $0, launchctl: repository.launchctl) }
    }

    func savePreferences() {
        preferencesStore.save(preferences)
    }
}
