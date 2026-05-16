import Foundation
import Observation

@Observable
final class ServicesListViewModel {
    var records: [LaunchServiceRecord]
    var searchText = ""
    var sidebarSelection: AppModel.SidebarSelection = .allServices

    init(records: [LaunchServiceRecord] = []) {
        self.records = records
    }

    var visibleRecords: [LaunchServiceRecord] {
        records.filter { record in
            switch sidebarSelection {
            case .failed:
                return record.runtime.health == .failed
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
        .sorted { $0.label < $1.label }
    }
}
