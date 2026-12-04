import Foundation

struct LaunchdPlistCodec {
    func decode(_ data: Data) throws -> LaunchdPlistDocument {
        guard let root = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Plist root is not a dictionary"))
        }
        let knownKeys: Set<String> = [
            "Label", "Program", "ProgramArguments", "RunAtLoad", "KeepAlive", "WorkingDirectory",
            "EnvironmentVariables", "StandardOutPath", "StandardErrorPath", "StartInterval"
        ]

        var unknown = root
            .filter { !knownKeys.contains($0.key) }
            .compactMapValues { ($0 as? AnyHashable).map(AnyEquatable.init) }

        let keepAlive: Bool
        if let boolValue = root["KeepAlive"] as? Bool {
            keepAlive = boolValue
        } else if let keepAliveValue = root["KeepAlive"], let hashable = keepAliveValue as? AnyHashable {
            unknown["KeepAlive"] = AnyEquatable(hashable)
            keepAlive = false
        } else {
            keepAlive = false
        }

        let labelValue = root["Label"] as? String
        guard let labelValue, !labelValue.trimmingCharacters(in: .whitespaces).isEmpty else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Missing or empty Label key"))
        }

        return LaunchdPlistDocument(
            label: labelValue,
            program: root["Program"] as? String,
            programArguments: root["ProgramArguments"] as? [String] ?? [],
            runAtLoad: root["RunAtLoad"] as? Bool ?? false,
            keepAlive: keepAlive,
            workingDirectory: root["WorkingDirectory"] as? String,
            environmentVariables: root["EnvironmentVariables"] as? [String: String] ?? [:],
            standardOutPath: root["StandardOutPath"] as? String,
            standardErrorPath: root["StandardErrorPath"] as? String,
            startInterval: root["StartInterval"] as? Int,
            unmappedValues: unknown
        )
    }

    func encode(_ document: LaunchdPlistDocument) throws -> Data {
        var root: [String: Any] = document.unmappedValues.mapValues(\.base)
        root["Label"] = document.label
        if let program = document.program { root["Program"] = program }
        if !document.programArguments.isEmpty { root["ProgramArguments"] = document.programArguments }
        root["RunAtLoad"] = document.runAtLoad
        if document.unmappedValues["KeepAlive"] == nil {
            root["KeepAlive"] = document.keepAlive
        }
        if let workingDirectory = document.workingDirectory { root["WorkingDirectory"] = workingDirectory }
        if !document.environmentVariables.isEmpty { root["EnvironmentVariables"] = document.environmentVariables }
        if let standardOutPath = document.standardOutPath { root["StandardOutPath"] = standardOutPath }
        if let standardErrorPath = document.standardErrorPath { root["StandardErrorPath"] = standardErrorPath }
        if let startInterval = document.startInterval { root["StartInterval"] = startInterval }

        return try PropertyListSerialization.data(fromPropertyList: root, format: .xml, options: 0)
    }
}
