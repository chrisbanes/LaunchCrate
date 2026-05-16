import Foundation
import Observation

@Observable
final class ServiceEditorViewModel {
    let existingRecord: LaunchServiceRecord?
    private let privilegePolicy: PrivilegePolicy

    var label: String
    var program: String
    var arguments: String
    var runAtLoad: Bool
    var keepAlive: Bool
    var standardOutPath: String
    var standardErrorPath: String

    init(record: LaunchServiceRecord?, privilegePolicy: PrivilegePolicy) {
        self.existingRecord = record
        self.privilegePolicy = privilegePolicy
        self.label = record?.document.label ?? ""
        self.program = record?.document.program ?? ""
        self.arguments = record?.document.programArguments.joined(separator: " ") ?? ""
        self.runAtLoad = record?.document.runAtLoad ?? true
        self.keepAlive = record?.document.keepAlive ?? false
        self.standardOutPath = record?.document.standardOutPath ?? ""
        self.standardErrorPath = record?.document.standardErrorPath ?? ""
    }

    var validationMessage: String? {
        guard !label.trimmingCharacters(in: .whitespaces).isEmpty,
              !program.trimmingCharacters(in: .whitespaces).isEmpty else {
            return "Label and executable path are required."
        }
        return nil
    }

    var canSave: Bool {
        validationMessage == nil && privilegePolicy.canEdit(scope: existingRecord?.scope ?? .userAgent)
    }

    var scopeWarning: String? {
        guard !(existingRecord.map { privilegePolicy.canEdit(scope: $0.scope) } ?? true) else { return nil }
        return "System services are read-only until privileged support is implemented."
    }

    var rawPreview: String {
        let data = try? LaunchdPlistCodec().encode(builtDocument)
        return String(data: data ?? Data(), encoding: .utf8) ?? ""
    }

    var builtDocument: LaunchdPlistDocument {
        let argumentsList = arguments.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        return LaunchdPlistDocument(
            label: label,
            program: program,
            programArguments: argumentsList,
            runAtLoad: runAtLoad,
            keepAlive: keepAlive,
            workingDirectory: nil,
            environmentVariables: [:],
            standardOutPath: standardOutPath.isEmpty ? nil : standardOutPath,
            standardErrorPath: standardErrorPath.isEmpty ? nil : standardErrorPath,
            startInterval: nil,
            unmappedValues: existingRecord?.document.unmappedValues ?? [:]
        )
    }
}
