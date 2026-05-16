import Foundation

struct LaunchdRepository {
    var discovery: ServiceDiscovery
    var launchctl: LaunchctlClient
    var diagnostics: DiagnosticsEngine
    var privilegePolicy: PrivilegePolicy

    func refreshServices() async throws -> [LaunchServiceRecord] {
        let services = try discovery.discoverServices()
        return try services.map { service in
            let runtime = try launchctl.status(for: service.label, scope: service.scope)
            let report = diagnostics.makeDiagnostics(document: service.document, runtime: runtime)
            return service.with(
                runtime: runtime,
                diagnostics: report,
                canEdit: privilegePolicy.canEdit(scope: service.scope),
                canControl: privilegePolicy.canControl(scope: service.scope)
            )
        }
    }

    func saveUserAgent(document: LaunchdPlistDocument) throws {
        let url = ServiceScope.userAgent.plistDirectory.appending(path: "\(document.label).plist")
        let data = try LaunchdPlistCodec().encode(document)
        try data.write(to: url, options: .atomic)
    }
}
