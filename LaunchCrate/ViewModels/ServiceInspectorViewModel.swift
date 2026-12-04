import AppKit
import Observation

@Observable
final class ServiceInspectorViewModel {
    enum Action {
        case enable
        case disable
        case start
        case stop
        case restart

        /// The case name doubles as the summary verb ("Couldn't restart: …").
        var verb: String { "\(self)" }
    }

    enum Tab: String, CaseIterable {
        case overview
        case diagnostics
    }

    private let launchctl: LaunchctlClient?
    private let workspace: WorkspaceOpening
    var record: LaunchServiceRecord
    var selectedTab: Tab = .overview
    private(set) var fileActionError: String?
    /// The inline action banner; cleared on dismiss or after the next successful action.
    private(set) var actionFailure: ActionFailure?

    init(record: LaunchServiceRecord, launchctl: LaunchctlClient? = nil, workspace: WorkspaceOpening = NSWorkspace.shared) {
        self.record = record
        self.launchctl = launchctl
        self.workspace = workspace
    }

    func openLog(_ file: LogFile) {
        fileActionError = workspace.open(URL(filePath: file.path)) ? nil : "Couldn't open \(file.path)."
    }

    func revealInFinder() {
        fileActionError = nil
        workspace.activateFileViewerSelecting([URL(filePath: record.plistPath)])
    }

    var warningBanner: String? {
        if record.lintError != nil { return "This plist can't be parsed, so it can't be controlled or edited." }
        guard !record.canControl else { return nil }
        return "Control actions are unavailable for this scope until privileged support is implemented."
    }

    /// Malformed user agents can't be edited but can still be trashed.
    var canDelete: Bool {
        record.canEdit || (record.lintError != nil && record.scope == .userAgent)
    }

    var deleteConfirmationMessage: String {
        if record.lintError != nil { return "\(record.plistPath) will be moved to the Trash." }
        return "\(record.label) will be unloaded and \(record.plistPath) moved to the Trash."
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
            try launchctl?.enable(record.service)
        case .disable:
            try launchctl?.disable(record.service)
        case .start:
            try launchctl?.start(record.service)
        case .stop:
            try launchctl?.stop(record.service)
        case .restart:
            try launchctl?.restart(record.service)
        }
    }

    func run(_ action: Action) {
        do {
            try perform(action)
            actionFailure = nil
        } catch {
            reportFailure(error, verb: action.verb)
        }
    }

    func reportFailure(_ error: Error, verb: String) {
        actionFailure = ActionFailure(verb: verb, error: error)
    }

    func clearActionFailure() {
        actionFailure = nil
    }
}
