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
        self.arguments = record?.document.programArguments.map { arg in
            arg.contains(" ") ? "\"\(arg)\"" : arg
        }.joined(separator: " ") ?? ""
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
        let data = try? codec.encode(builtDocument)
        return String(data: data ?? Data(), encoding: .utf8) ?? ""
    }

    private let codec = LaunchdPlistCodec()

    var builtDocument: LaunchdPlistDocument {
        let argumentsList = parseArguments(arguments)
        return LaunchdPlistDocument(
            label: label,
            program: program,
            programArguments: argumentsList,
            runAtLoad: runAtLoad,
            keepAlive: keepAlive,
            workingDirectory: existingRecord?.document.workingDirectory,
            environmentVariables: existingRecord?.document.environmentVariables ?? [:],
            standardOutPath: standardOutPath.isEmpty ? nil : standardOutPath,
            standardErrorPath: standardErrorPath.isEmpty ? nil : standardErrorPath,
            startInterval: existingRecord?.document.startInterval,
            unmappedValues: existingRecord?.document.unmappedValues ?? [:]
        )
    }

    private func parseArguments(_ input: String) -> [String] {
        var result: [String] = []
        var current = ""
        var inQuotes = false
        var quoteChar: Character?
        var iterator = input.makeIterator()
        while let char = iterator.next() {
            if char == "\\" {
                if let next = iterator.next() {
                    if inQuotes && next != quoteChar && next != "\\" {
                        current.append(char)
                        current.append(next)
                    } else {
                        current.append(next)
                    }
                }
            } else if inQuotes {
                if char == quoteChar {
                    inQuotes = false
                    quoteChar = nil
                } else {
                    current.append(char)
                }
            } else if char == "\"" || char == "'" {
                inQuotes = true
                quoteChar = char
            } else if char == " " || char == "\t" {
                if !current.isEmpty {
                    result.append(current)
                    current = ""
                }
            } else {
                current.append(char)
            }
        }
        if !current.isEmpty {
            result.append(current)
        }
        return result
    }
}
