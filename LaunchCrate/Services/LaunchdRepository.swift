import Foundation

struct LaunchdRepository {
    let discovery: ServiceDiscovery
    let launchctl: LaunchctlClient
    let diagnostics: DiagnosticsEngine
    let privilegePolicy: PrivilegePolicy

    func refreshServices() async throws -> [LaunchServiceRecord] {
        let services = try discovery.discoverServices()
        // One print-disabled call per launchd domain that has services.
        var disabledByDomain: [String: Set<String>] = [:]
        return try services.map { service in
            let domain = launchctl.domainTarget(for: service.scope)
            if disabledByDomain[domain] == nil {
                disabledByDomain[domain] = try launchctl.disabledLabels(scope: service.scope)
            }
            let runtime = try launchctl.status(for: service, disabledLabels: disabledByDomain[domain] ?? [])
            let report = diagnostics.makeDiagnostics(document: service.document, runtime: runtime)
            return service.with(
                runtime: runtime,
                diagnostics: report,
                canEdit: privilegePolicy.canEdit(scope: service.scope),
                canControl: privilegePolicy.canControl(scope: service.scope)
            )
        }
    }

    func saveUserService(document: LaunchdPlistDocument) throws {
        let label = document.label
        guard !label.contains("/"), !label.contains("..") else {
            throw CocoaError(.fileWriteInvalidFileName)
        }
        let url = ServiceScope.userAgent.plistDirectory.appending(path: "\(label).plist")
        let data = try LaunchdPlistCodec().encode(document)
        try data.write(to: url, options: .atomic)
    }
}
