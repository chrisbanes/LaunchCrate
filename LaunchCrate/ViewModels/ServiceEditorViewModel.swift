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
    var workingDirectory: String
    var environmentEntries: [EnvironmentEntry]
    var startInterval: String
    /// Separates "no calendar" from an empty calendar entry, which launchd runs every minute.
    var calendarEnabled: Bool
    var calendarMinute: String
    var calendarHour: String
    var calendarWeekday: String
    var calendarDay: String
    var calendarMonth: String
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
        self.workingDirectory = record?.document.workingDirectory ?? ""
        self.environmentEntries = (record?.document.environmentVariables ?? [:]).sorted { $0.key < $1.key }
            .map { EnvironmentEntry(key: $0.key, value: $0.value) }
        self.startInterval = record?.document.startInterval.map(String.init) ?? ""
        let calendar = record?.document.startCalendarInterval
        self.calendarEnabled = calendar != nil
        self.calendarMinute = calendar?.minute.map(String.init) ?? ""
        self.calendarHour = calendar?.hour.map(String.init) ?? ""
        self.calendarWeekday = calendar?.weekday.map(String.init) ?? ""
        self.calendarDay = calendar?.day.map(String.init) ?? ""
        self.calendarMonth = calendar?.month.map(String.init) ?? ""
    }

    /// A guided key the decoder couldn't map (e.g. an array calendar or a KeepAlive dictionary).
    /// The editor shows it read-only and never writes it, so the source value survives a save.
    func isAdvanced(_ key: String) -> Bool {
        existingRecord?.document.unmappedValues[key] != nil
    }

    /// Rename means create a new service, then delete the old one, so an existing label is fixed.
    var isLabelEditable: Bool { existingRecord == nil }

    var saveNote: String? {
        guard existingRecord != nil else { return nil }
        return "If this service is loaded, Save reloads it so the change takes effect. An unloaded service is only written to disk."
    }

    func addEnvironmentVariable() {
        environmentEntries.append(EnvironmentEntry(key: "", value: ""))
    }

    func removeEnvironmentVariable(id: EnvironmentEntry.ID) {
        environmentEntries.removeAll { $0.id == id }
    }

    var validationMessage: String? {
        guard !label.trimmed.isEmpty, !program.trimmed.isEmpty else {
            return "Label and executable path are required."
        }
        if isLabelEditable, !LaunchdRepository.isValidLabel(label) {
            return ServiceLifecycleError.invalidLabel(label).errorDescription
        }
        if !isAdvanced("StartInterval"), !startInterval.trimmed.isEmpty, (Int(startInterval.trimmed) ?? 0) <= 0 {
            return "Start interval must be a whole number of seconds greater than 0."
        }
        if calendarEnabled, !isAdvanced("StartCalendarInterval") {
            let fields = [
                ("Minute", calendarMinute, 0...59), ("Hour", calendarHour, 0...23), ("Weekday", calendarWeekday, 0...7),
                ("Day", calendarDay, 1...31), ("Month", calendarMonth, 1...12)
            ]
            for (name, value, range) in fields
            where !value.trimmed.isEmpty && !(Int(value.trimmed).map(range.contains) ?? false) {
                return "\(name) must be between \(range.lowerBound) and \(range.upperBound)."
            }
        }
        if !isAdvanced("EnvironmentVariables") {
            let keys = activeEnvironmentEntries.map(\.key.trimmed)
            if keys.contains("") { return "Environment variable names can't be empty." }
            if Set(keys).count != keys.count { return "Environment variable names must be unique." }
        }
        return nil
    }

    var scheduleWarning: String? {
        // An advanced key's guided property is nil, so these mirror what builtDocument would contain.
        let hasInterval = isAdvanced("StartInterval") || Int(startInterval.trimmed) != nil
        let hasCalendar = isAdvanced("StartCalendarInterval") || calendarEnabled
        guard hasInterval && hasCalendar else { return nil }
        return "StartInterval and StartCalendarInterval are both set; launchd runs the job on both schedules."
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
        fileActionError = nil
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
        document.label = existingRecord?.document.label ?? label
        document.program = program
        document.programArguments = parseArguments(arguments)
        document.runAtLoad = runAtLoad
        document.standardOutPath = standardOutPath.isEmpty ? nil : standardOutPath
        document.standardErrorPath = standardErrorPath.isEmpty ? nil : standardErrorPath
        // Skip advanced keys: the codec would otherwise overwrite the unmapped source value.
        if !isAdvanced("KeepAlive") { document.keepAlive = keepAlive }
        if !isAdvanced("WorkingDirectory") { document.workingDirectory = workingDirectory.isEmpty ? nil : workingDirectory }
        if !isAdvanced("EnvironmentVariables") {
            // Duplicates block save; keep the last so the preview still renders meanwhile.
            document.environmentVariables = Dictionary(
                activeEnvironmentEntries.map { ($0.key, $0.value) }, uniquingKeysWith: { _, last in last }
            )
        }
        if !isAdvanced("StartInterval") { document.startInterval = Int(startInterval.trimmed) }
        if !isAdvanced("StartCalendarInterval") {
            document.startCalendarInterval = calendarEnabled ? LaunchdCalendarInterval(
                minute: Int(calendarMinute.trimmed), hour: Int(calendarHour.trimmed),
                weekday: Int(calendarWeekday.trimmed), day: Int(calendarDay.trimmed), month: Int(calendarMonth.trimmed)
            ) : nil
        }
        return document
    }

    /// Rows with both name and value empty are placeholders and are ignored.
    private var activeEnvironmentEntries: [EnvironmentEntry] {
        environmentEntries.filter { !($0.key.isEmpty && $0.value.isEmpty) }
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

struct EnvironmentEntry: Identifiable {
    let id = UUID()
    var key: String
    var value: String
}

private extension String {
    var trimmed: String { trimmingCharacters(in: .whitespaces) }
}
