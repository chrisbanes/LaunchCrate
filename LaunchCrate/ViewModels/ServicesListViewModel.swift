import Foundation
import Observation

@Observable
final class ServicesListViewModel {
    var records: [LaunchServiceRecord]
    var searchText = ""
    var sidebarSelection: AppModel.SidebarSelection = .allServices
    var sortMode: AppPreferences.SortMode = .label

    init(records: [LaunchServiceRecord] = []) {
        self.records = records
    }

    var visibleRecords: [LaunchServiceRecord] {
        records.filter { record in
            switch sidebarSelection {
            case .failed:
                return record.runtime.status == .failed
            case .userAgents:
                return record.scope == .userAgent
            case .localAgents:
                return record.scope == .localAgent
            case .systemDaemons:
                return record.scope == .systemDaemon
            case .allServices, .preferences:
                return true
            }
        }
        .filter { searchText.isEmpty || $0.label.localizedCaseInsensitiveContains(searchText) }
        .sorted { lhs, rhs in
            switch sortMode {
            case .label:
                return lhs.label < rhs.label
            case .health:
                return statusOrder(lhs.runtime.status) < statusOrder(rhs.runtime.status)
            }
        }
    }

    private func statusOrder(_ status: ServiceRuntimeState.Status) -> Int {
        switch status {
        case .running: return 0
        case .idle: return 1
        case .stopped: return 2
        case .failed: return 3
        }
    }
}
