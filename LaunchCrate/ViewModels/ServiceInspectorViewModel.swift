import Foundation
import Observation

@Observable
final class ServiceInspectorViewModel {
    enum Action {
        case enable
        case disable
        case start
        case stop
        case restart
    }

    enum Tab: String, CaseIterable {
        case overview
        case diagnostics
    }

    private let launchctl: LaunchctlClient?
    var record: LaunchServiceRecord
    var selectedTab: Tab = .overview

    init(record: LaunchServiceRecord, launchctl: LaunchctlClient? = nil) {
        self.record = record
        self.launchctl = launchctl
    }

    var warningBanner: String? {
        guard !record.canControl else { return nil }
        return "Control actions are unavailable for this scope until privileged support is implemented."
    }

    enum ActionError: LocalizedError {
        case controlUnavailable

        var errorDescription: String? {
            switch self {
            case .controlUnavailable:
                return "Control actions are unavailable for this scope."
            }
        }
    }

    func perform(_ action: Action) throws {
        guard record.canControl else { throw ActionError.controlUnavailable }
        switch action {
        case .enable:
            try launchctl?.enable(label: record.label, scope: record.scope)
        case .disable:
            try launchctl?.disable(label: record.label, scope: record.scope)
        case .start:
            try launchctl?.start(label: record.label, scope: record.scope)
        case .stop:
            try launchctl?.stop(label: record.label, scope: record.scope)
        case .restart:
            try launchctl?.restart(label: record.label, scope: record.scope)
        }
    }
}
