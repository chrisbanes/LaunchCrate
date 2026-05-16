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

    init(repository: LaunchdRepository = LaunchdRepository(discovery: ServiceDiscovery(fileManager: FileManager.default, codec: LaunchdPlistCodec()), launchctl: LaunchctlClient(processRunner: ProcessRunner()), diagnostics: DiagnosticsEngine(fileExists: { FileManager.default.fileExists(atPath: $0) }), privilegePolicy: PrivilegePolicy()), preferencesStore: PreferencesStoring = PreferencesStore()) {
        self.repository = repository
        self.preferencesStore = preferencesStore
        self.preferences = preferencesStore.load()
    }

    func refresh() async throws {
        let records = try await repository.refreshServices()
        listViewModel.records = records
        selectedRecord = records.first
    }

    func savePreferences() {
        preferencesStore.save(preferences)
    }
}
