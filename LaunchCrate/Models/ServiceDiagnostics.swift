import Foundation

struct ServiceDiagnostics: Equatable {
    var summary: String
    var likelyCause: String
    var warnings: [String]
    var rawDetails: String
    var logFiles: [LogFile] = []
}

struct LogFile: Equatable {
    let title: String
    let path: String
    let exists: Bool
}

extension LaunchService {
    func with(runtime: ServiceRuntimeState, diagnostics: ServiceDiagnostics, canEdit: Bool, canControl: Bool) -> LaunchServiceRecord {
        LaunchServiceRecord(service: self, runtime: runtime, diagnostics: diagnostics, canEdit: canEdit, canControl: canControl)
    }
}

struct LaunchServiceRecord: Identifiable, Equatable {
    let service: LaunchService
    let runtime: ServiceRuntimeState
    let diagnostics: ServiceDiagnostics
    let canEdit: Bool
    let canControl: Bool

    var id: String { service.id }
    var label: String { service.label }
    var scope: ServiceScope { service.scope }
    var plistPath: String { service.plistPath }
    var document: LaunchdPlistDocument { service.document }
    var lintError: String? { service.lintError }
}
