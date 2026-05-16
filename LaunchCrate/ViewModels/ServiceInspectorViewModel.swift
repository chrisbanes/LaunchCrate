import Foundation
import Observation

@Observable
final class ServiceInspectorViewModel {
    enum Tab: String, CaseIterable {
        case overview
        case diagnostics
    }

    var record: LaunchServiceRecord
    var selectedTab: Tab = .overview

    init(record: LaunchServiceRecord) {
        self.record = record
    }

    var warningBanner: String? {
        guard !record.canControl else { return nil }
        return "Control actions are unavailable for this scope until privileged support is implemented."
    }
}
