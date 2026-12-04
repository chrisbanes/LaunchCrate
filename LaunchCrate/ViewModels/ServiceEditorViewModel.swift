import AppKit
import Observation

@Observable
final class ServiceEditorViewModel {
    let existingRecord: LaunchServiceRecord?
    private let privilegePolicy: PrivilegePolicy
    private let workspace: WorkspaceOpening

    var label: String
    var program: String
    var arguments: String
    var runAtLoad: Bool
    var keepAlive: Bool
    var standardOutPath: String
    var standardErrorPath: String
    private(set) var fileActionError: String?

    init(record: LaunchServiceRecord?, privilegePolicy: PrivilegePolicy, workspace: WorkspaceOpening = NSWorkspace.shared) {
        self.existingRecord = record
        self.privilegePolicy = privilegePolicy
        self.workspace = workspace
        self.label = record?.document.label ?? ""
        self.program = record?.document.program ?? ""
        self.arguments = record?.document.programArguments.map(Self.quoteArgument).joined(separator: " ") ?? ""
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

    var plistURL: URL? {
        existingRecord.map { URL(fileURLWithPath: $0.plistPath) }
    }

    func revealInFinder() {
        guard let plistURL else { return }
        workspace.activateFileViewerSelecting([plistURL])
    }

    func openInEditor() {
        guard let plistURL else { return }
        fileActionError = workspace.open(plistURL) ? nil : "Couldn't open \(plistURL.path)."
    }

    var rawPreview: String {
        let data = try? LaunchdPlistCodec().encode(builtDocument)
        return String(data: data ?? Data(), encoding: .utf8) ?? ""
    }

    var builtDocument: LaunchdPlistDocument {
        // Start from the existing document so fields the editor doesn't expose survive a save.
        var document = existingRecord?.document ?? LaunchdPlistDocument(
            label: "", program: nil, programArguments: [], runAtLoad: false, keepAlive: false,
            workingDirectory: nil, environmentVariables: [:], standardOutPath: nil, standardErrorPath: nil,
            startInterval: nil, unmappedValues: [:]
        )
        document.label = label
        document.program = program
        document.programArguments = parseArguments(arguments)
        document.runAtLoad = runAtLoad
        document.keepAlive = keepAlive
        document.standardOutPath = standardOutPath.isEmpty ? nil : standardOutPath
        document.standardErrorPath = standardErrorPath.isEmpty ? nil : standardErrorPath
        return document
    }

    /// Inverse of `parseArguments`: single-quotes any argument the parser would otherwise reinterpret.
    private static func quoteArgument(_ arg: String) -> String {
        guard arg.isEmpty || arg.contains(where: { " \t\"'\\".contains($0) }) else { return arg }
        let escaped = arg.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "'", with: "\\'")
        return "'\(escaped)'"
    }

    private func parseArguments(_ input: String) -> [String] {
        var result: [String] = []
        var current = ""
        var quoteChar: Character?
        var quoted = false // a quoted word counts even when empty, e.g. ''
        var iterator = input.makeIterator()
        while let char = iterator.next() {
            if char == "\\" {
                guard let next = iterator.next() else { break }
                if quoteChar != nil && next != quoteChar && next != "\\" {
                    current.append(char)
                }
                current.append(next)
            } else if let openQuote = quoteChar {
                if char == openQuote {
                    quoteChar = nil
                } else {
                    current.append(char)
                }
            } else if char == "\"" || char == "'" {
                quoteChar = char
                quoted = true
            } else if char == " " || char == "\t" {
                if quoted || !current.isEmpty {
                    result.append(current)
                    current = ""
                    quoted = false
                }
            } else {
                current.append(char)
            }
        }
        if quoted || !current.isEmpty {
            result.append(current)
        }
        return result
    }
}
