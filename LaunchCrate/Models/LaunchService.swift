import Foundation

struct LaunchService: Identifiable, Equatable {
    let id: String
    let label: String
    let scope: ServiceScope
    let plistPath: String
    let document: LaunchdPlistDocument
    /// Why the plist couldn't be parsed; such a service is listed read-only and never passed to launchctl.
    let lintError: String?

    init(label: String, scope: ServiceScope, plistPath: String, document: LaunchdPlistDocument, lintError: String? = nil) {
        self.id = "\(scope.rawValue):\(label)"
        self.label = label
        self.scope = scope
        self.plistPath = plistPath
        self.document = document
        self.lintError = lintError
    }
}
