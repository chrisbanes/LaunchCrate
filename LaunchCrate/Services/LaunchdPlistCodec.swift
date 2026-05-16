import Foundation

struct LaunchdPlistCodec {
    func decode(_ data: Data) throws -> LaunchdPlistDocument {
        let root = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] ?? [:]
        let knownKeys: Set<String> = [
            "Label", "Program", "ProgramArguments", "RunAtLoad", "KeepAlive", "WorkingDirectory",
            "EnvironmentVariables", "StandardOutPath", "StandardErrorPath", "StartInterval"
        ]

        let unknown = root
            .filter { !knownKeys.contains($0.key) }
            .reduce(into: [String: AnyEquatable]()) { partial, item in
                if let hashable = item.value as? AnyHashable {
                    partial[item.key] = AnyEquatable(hashable)
                }
            }

        return LaunchdPlistDocument(
            label: root["Label"] as? String ?? "",
            program: root["Program"] as? String,
            programArguments: root["ProgramArguments"] as? [String] ?? [],
            runAtLoad: root["RunAtLoad"] as? Bool ?? false,
            keepAlive: root["KeepAlive"] as? Bool ?? false,
            workingDirectory: root["WorkingDirectory"] as? String,
            environmentVariables: root["EnvironmentVariables"] as? [String: String] ?? [:],
            standardOutPath: root["StandardOutPath"] as? String,
            standardErrorPath: root["StandardErrorPath"] as? String,
            startInterval: root["StartInterval"] as? Int,
            unmappedValues: unknown
        )
    }

    func encode(_ document: LaunchdPlistDocument) throws -> Data {
        var root: [String: Any] = document.unmappedValues.mapValues(\.value.base)
        root["Label"] = document.label
        if let program = document.program { root["Program"] = program }
        if !document.programArguments.isEmpty { root["ProgramArguments"] = document.programArguments }
        root["RunAtLoad"] = document.runAtLoad
        root["KeepAlive"] = document.keepAlive
        if let workingDirectory = document.workingDirectory { root["WorkingDirectory"] = workingDirectory }
        if !document.environmentVariables.isEmpty { root["EnvironmentVariables"] = document.environmentVariables }
        if let standardOutPath = document.standardOutPath { root["StandardOutPath"] = standardOutPath }
        if let standardErrorPath = document.standardErrorPath { root["StandardErrorPath"] = standardErrorPath }
        if let startInterval = document.startInterval { root["StartInterval"] = startInterval }

        return try PropertyListSerialization.data(fromPropertyList: root, format: .xml, options: 0)
    }
}
