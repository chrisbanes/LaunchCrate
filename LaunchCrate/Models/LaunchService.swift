import Foundation

struct LaunchService: Identifiable, Equatable {
    let id: String
    let label: String
    let scope: ServiceScope
    let plistPath: String
    let document: LaunchdPlistDocument

    init(label: String, scope: ServiceScope, plistPath: String, document: LaunchdPlistDocument) {
        self.id = "\(scope.rawValue):\(label)"
        self.label = label
        self.scope = scope
        self.plistPath = plistPath
        self.document = document
    }
}
