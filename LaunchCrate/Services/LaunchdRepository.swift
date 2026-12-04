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
            if let lintError = service.lintError {
                return service.with(runtime: ServiceRuntimeState(status: .stopped), diagnostics: diagnostics.makeMalformedDiagnostics(lintError: lintError), canEdit: false, canControl: false)
            }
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

    /// `^[A-Za-z0-9._-]+$`, checked per character because a regex `$` also matches before a trailing newline.
    static func isValidLabel(_ label: String) -> Bool {
        !label.isEmpty && label.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || "._-".contains($0)) }
    }

    /// Writes the service's own plist, then reloads it only if launchd currently has it loaded.
    /// A launchd failure after the write throws `PlistWrittenError`.
    func saveUserService(_ service: LaunchService, document: LaunchdPlistDocument) throws {
        guard service.scope == .userAgent else { throw ServiceLifecycleError.notEditable }
        try discovery.fileManager.write(LaunchdPlistCodec().encode(document), toFile: service.plistPath)
        try afterWrite {
            if try launchctl.isLoaded(service) {
                try launchctl.stop(service)
                try launchctl.bootstrap(service)
            }
        }
    }

    /// Validates, writes `<label>.plist` to the user LaunchAgents directory, then enables and loads it.
    /// A launchd failure after the write throws `PlistWrittenError`.
    func createUserService(_ document: LaunchdPlistDocument) throws -> LaunchService {
        let label = document.label
        guard Self.isValidLabel(label) else { throw ServiceLifecycleError.invalidLabel(label) }
        // Same path construction as discovery, so the created id round-trips through refresh.
        let path = URL(filePath: ServiceScope.userAgent.plistDirectory.path(percentEncoded: false)).appending(path: "\(label).plist").path(percentEncoded: false)
        guard !discovery.fileManager.fileExists(atPath: path) else { throw ServiceLifecycleError.fileExists(path) }
        let service = LaunchService(label: label, scope: .userAgent, plistPath: path, document: document)
        guard try !launchctl.isLoaded(service) else { throw ServiceLifecycleError.labelInUse(label) }
        try discovery.fileManager.write(LaunchdPlistCodec().encode(document), toFile: path)
        try afterWrite { try launchctl.enable(service) }
        return service
    }

    private func afterWrite(_ reconcile: () throws -> Void) throws {
        do { try reconcile() } catch { throw PlistWrittenError(underlying: error) }
    }

    /// Unloads the service if loaded, then moves its plist to the Trash. A failed bootout trashes nothing.
    /// A malformed plist is never passed to launchctl; it is only trashed.
    func deleteUserService(_ service: LaunchService) throws {
        guard service.scope == .userAgent else { throw ServiceLifecycleError.notEditable }
        if service.lintError == nil, try launchctl.isLoaded(service) {
            try launchctl.stop(service)
        }
        try discovery.fileManager.trashItem(at: URL(filePath: service.plistPath))
    }
}

/// The plist change reached disk, then a later step (launchd or a refresh) failed.
/// Any other error from save or create means nothing was written.
struct PlistWrittenError: LocalizedError {
    let underlying: Error
    var errorDescription: String? { underlying.localizedDescription }
}

enum ServiceLifecycleError: LocalizedError, Equatable {
    case invalidLabel(String)
    case fileExists(String)
    case labelInUse(String)
    case notEditable

    var errorDescription: String? {
        switch self {
        case .invalidLabel(let label):
            return "Label \"\(label)\" may contain only letters, numbers, periods, underscores and hyphens."
        case .fileExists(let path):
            return "A file already exists at \(path)."
        case .labelInUse(let label):
            return "launchd already has a service labelled \(label)."
        case .notEditable:
            return "Only user LaunchAgents can be changed."
        }
    }
}
