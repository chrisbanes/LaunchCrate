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
            isExecutable: DiagnosticsEngine.hasAnyExecuteBit(atPath:)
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
        let record = records.first { $0.id == id } ?? records.first { $0.id == previous } ?? records.first
        if let record, let inspector = inspectorViewModel, inspector.record.id == record.id {
            // Same service: update in place so the action banner, tab and other inspector state survive.
            selectedRecord = record
            inspector.record = record
        } else {
            selectRecord(record)
        }
        errorMessage = nil
    }

    func refreshReportingErrors() async {
        do {
            try await refresh()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Runs a control action on the selected service, then refreshes whether or not it failed.
    @MainActor
    func perform(_ action: ServiceInspectorViewModel.Action) async {
        let inspector = inspectorViewModel
        var failure: Error?
        do { try inspector?.perform(action) } catch { failure = error }
        await refreshReportingErrors()
        guard let id = inspector?.record.id else { return }
        if let failure {
            // Reported after the refresh so it survives the service disappearing from the list.
            reportFailure(failure, verb: action.verb, recordID: id)
        } else if inspectorViewModel?.record.id == id {
            inspectorViewModel?.clearActionFailure()
        }
    }

    /// Shows a failure on the inspector of `recordID`, or on the window banner when that service isn't selected.
    func reportFailure(_ error: Error, verb: String, recordID: String) {
        if let inspector = inspectorViewModel, inspector.record.id == recordID {
            inspector.reportFailure(error, verb: verb)
        } else {
            errorMessage = ActionFailure(verb: verb, error: error).summary
        }
    }

    /// Selects the new service, also when launchd failed after the plist was written.
    func createService(_ document: LaunchdPlistDocument) async throws {
        let id = LaunchService(label: document.label, scope: .userAgent, plistPath: "", document: document).id
        try await performThenRefresh(verb: "create", recordID: id, selecting: id) { _ = try repository.createUserService(document) }
    }

    func saveService(_ record: LaunchServiceRecord, document: LaunchdPlistDocument) async throws {
        try await performThenRefresh(verb: "save", recordID: record.id) { try repository.saveUserService(record.service, document: document) }
    }

    func deleteService(_ record: LaunchServiceRecord) async throws {
        try await performThenRefresh(verb: "delete", recordID: record.id) { try repository.deleteUserService(record.service) }
    }

    /// Refreshes even after a partial failure, so the list matches disk and launchd, then rethrows
    /// the operation's error in preference to a refresh error. The failure is also reported on
    /// `recordID`'s inspector (or the window banner); success clears the inspector banner.
    private func performThenRefresh(verb: String, recordID: String, selecting id: String? = nil, _ operation: () throws -> Void) async throws {
        var failure: Error?
        do { try operation() } catch { failure = error }
        do {
            try await refresh(selecting: id)
        } catch {
            // The change reached disk and only the refresh failed: report it as a refresh failure, not a failed action.
            if failure == nil {
                errorMessage = error.localizedDescription
                // The action itself succeeded, so drop an earlier failure shown for this service.
                if inspectorViewModel?.record.id == recordID { inspectorViewModel?.clearActionFailure() }
                throw PlistWrittenError(underlying: error)
            }
        }
        if let failure {
            reportFailure(failure, verb: verb, recordID: recordID)
            throw failure
        }
        inspectorViewModel?.clearActionFailure()
    }

    func selectRecord(_ record: LaunchServiceRecord?) {
        selectedRecord = record
        inspectorViewModel = record.map { ServiceInspectorViewModel(record: $0, launchctl: repository.launchctl) }
    }

    func savePreferences() {
        preferencesStore.save(preferences)
    }
}
