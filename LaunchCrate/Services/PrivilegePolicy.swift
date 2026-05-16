import Foundation

struct PrivilegePolicy {
    func canEdit(scope: ServiceScope) -> Bool {
        scope == .userAgent
    }

    func canControl(scope: ServiceScope) -> Bool {
        scope == .userAgent
    }
}
