import XCTest
@testable import LaunchCrate

final class ServiceEditorViewModelTests: XCTestCase {
    func testValidationRequiresLabelAndExecutable() {
        let model = ServiceEditorViewModel(record: nil, privilegePolicy: PrivilegePolicy())

        model.label = ""
        model.program = ""

        XCTAssertEqual(model.validationMessage, "Label and executable path are required.")
        XCTAssertFalse(model.canSave)
    }

    func testSystemScopeShowsReadOnlyWarning() {
        let model = ServiceEditorViewModel(record: sampleRecord(label: "com.example.system", scope: .systemDaemon, canEdit: false), privilegePolicy: PrivilegePolicy())

        XCTAssertEqual(model.scopeWarning, "System services are read-only until privileged support is implemented.")
    }

    private func record(editing edit: (inout LaunchdPlistDocument) throws -> Void) rethrows -> LaunchServiceRecord {
        let base = sampleRecord(label: "com.example.test")
        var document = base.document
        try edit(&document)
        return LaunchService(label: base.label, scope: base.scope, plistPath: base.plistPath, document: document)
            .with(runtime: base.runtime, diagnostics: base.diagnostics, canEdit: base.canEdit, canControl: base.canControl)
    }

    func testArgumentsRoundTripWithSpaces() {
        let record = record { $0.programArguments = ["/usr/bin/env", "swift", "run", "my tool"] }
        let model = ServiceEditorViewModel(record: record, privilegePolicy: PrivilegePolicy())

        XCTAssertTrue(model.arguments.contains("'my tool'"))
        XCTAssertEqual(model.builtDocument.programArguments, ["/usr/bin/env", "swift", "run", "my tool"])
    }

    func testArgumentsWithMetacharactersRoundTripUnchanged() {
        let original = ["/bin/sh", "-c", #"grep '\d+' "x""#, "", #"a\b"#, #"it's"#, "unmatched\"quote", "tab\there"]
        let model = ServiceEditorViewModel(record: record { $0.programArguments = original }, privilegePolicy: PrivilegePolicy())

        XCTAssertEqual(model.builtDocument.programArguments, original)
    }

    func testArgumentsHandlesEscapedQuotes() {
        let model = ServiceEditorViewModel(record: nil, privilegePolicy: PrivilegePolicy())
        model.label = "test"
        model.program = "/usr/bin/true"
        model.arguments = #"arg1 "arg two" 'arg three' arg\"four"#

        XCTAssertEqual(model.builtDocument.programArguments, ["arg1", "arg two", "arg three", "arg\"four"])
    }

    func testStartIntervalPreservedFromExistingRecord() {
        let record = record { $0.startInterval = 300 }
        let model = ServiceEditorViewModel(record: record, privilegePolicy: PrivilegePolicy())

        XCTAssertEqual(model.builtDocument.startInterval, 300)
    }

    func testRevealInFinderSelectsPlist() {
        let workspace = RecordingWorkspace()
        let model = ServiceEditorViewModel(record: sampleRecord(label: "com.example.test"), privilegePolicy: PrivilegePolicy(), workspace: workspace)

        model.revealInFinder()

        XCTAssertEqual(workspace.revealed, [[URL(fileURLWithPath: "/tmp/com.example.test.plist")]])
    }

    func testOpenInEditorOpensPlist() {
        let workspace = RecordingWorkspace()
        let model = ServiceEditorViewModel(record: sampleRecord(label: "com.example.test"), privilegePolicy: PrivilegePolicy(), workspace: workspace)
        let url = URL(fileURLWithPath: "/tmp/com.example.test.plist")

        model.openInEditor()
        XCTAssertEqual(workspace.opened, [url])
        XCTAssertNil(model.fileActionError)

        workspace.openResult = false
        model.openInEditor()
        XCTAssertEqual(model.fileActionError, "Couldn't open /tmp/com.example.test.plist.")

        workspace.openResult = true
        model.openInEditor()
        XCTAssertNil(model.fileActionError)
        XCTAssertEqual(workspace.opened, [url, url, url])
    }

    func testFileActionsUnavailableWithoutFile() {
        let workspace = RecordingWorkspace()
        let model = ServiceEditorViewModel(record: nil, privilegePolicy: PrivilegePolicy(), workspace: workspace)

        model.revealInFinder()
        model.openInEditor()

        XCTAssertNil(model.plistURL)
        XCTAssertTrue(workspace.revealed.isEmpty)
        XCTAssertTrue(workspace.opened.isEmpty)
    }

    func testScheduleFieldsSeedAndBuild() throws {
        let record = try record { $0 = try LaunchdPlistCodec().decode(try fixtureData(named: "schedule-fields-agent")) }
        let model = ServiceEditorViewModel(record: record, privilegePolicy: PrivilegePolicy())

        XCTAssertEqual(model.workingDirectory, "/tmp/work")
        XCTAssertEqual(model.environmentEntries.map(\.key), ["MODE", "PATH"])
        XCTAssertEqual(model.environmentEntries.map(\.value), ["test", "/usr/bin"])
        XCTAssertEqual(model.startInterval, "300")
        XCTAssertTrue(model.calendarEnabled)
        XCTAssertEqual(model.calendarHour, "3")
        XCTAssertEqual(model.calendarMinute, "15")
        var expected = record.document
        expected.program = "" // builtDocument has always written the Program field as typed
        XCTAssertEqual(model.builtDocument, expected)
    }

    func testEnvironmentAddRemove() throws {
        let model = ServiceEditorViewModel(record: nil, privilegePolicy: PrivilegePolicy())

        model.addEnvironmentVariable()
        model.environmentEntries[0].key = "K"
        model.environmentEntries[0].value = "V"
        model.addEnvironmentVariable()
        XCTAssertEqual(model.builtDocument.environmentVariables, ["K": "V"])

        model.removeEnvironmentVariable(id: model.environmentEntries[0].id)
        XCTAssertEqual(model.builtDocument.environmentVariables, [:])
        XCTAssertEqual(model.environmentEntries.count, 1)
    }

    func testInvalidValuesBlockSave() {
        let model = ServiceEditorViewModel(record: nil, privilegePolicy: PrivilegePolicy())
        model.label = "com.example.test"
        model.program = "/usr/bin/true"
        XCTAssertTrue(model.canSave)

        func assertBlocked(_ message: String, line: UInt = #line) {
            XCTAssertEqual(model.validationMessage, message, line: line)
            XCTAssertFalse(model.canSave, line: line)
        }

        for value in ["0", "-5", "abc"] {
            model.startInterval = value
            assertBlocked("Start interval must be a whole number of seconds greater than 0.")
        }
        model.startInterval = ""
        XCTAssertTrue(model.canSave)

        model.calendarEnabled = true
        let cases: [(ReferenceWritableKeyPath<ServiceEditorViewModel, String>, String, String)] = [
            (\.calendarMinute, "60", "Minute must be between 0 and 59."),
            (\.calendarHour, "24", "Hour must be between 0 and 23."),
            (\.calendarWeekday, "8", "Weekday must be between 0 and 7."),
            (\.calendarDay, "0", "Day must be between 1 and 31."),
            (\.calendarMonth, "13", "Month must be between 1 and 12."),
            (\.calendarMinute, "x", "Minute must be between 0 and 59.")
        ]
        for (field, value, message) in cases {
            model[keyPath: field] = value
            assertBlocked(message)
            model[keyPath: field] = ""
            XCTAssertTrue(model.canSave)
        }

        model.addEnvironmentVariable()
        model.addEnvironmentVariable()
        model.environmentEntries[0].key = "A"
        model.environmentEntries[1].key = "A"
        assertBlocked("Environment variable names must be unique.")
        model.environmentEntries[1].key = "B"
        XCTAssertTrue(model.canSave)

        model.environmentEntries[1].key = ""
        model.environmentEntries[1].value = "v"
        assertBlocked("Environment variable names can't be empty.")
        model.environmentEntries[1].value = ""
        XCTAssertTrue(model.canSave)
    }

    func testValidBoundariesAllowSave() {
        let model = ServiceEditorViewModel(record: nil, privilegePolicy: PrivilegePolicy())
        model.label = "com.example.test"
        model.program = "/usr/bin/true"
        model.calendarEnabled = true
        XCTAssertEqual(model.builtDocument.startCalendarInterval, .init(minute: nil, hour: nil, weekday: nil, day: nil, month: nil))

        for minute in ["0", "59"] {
            model.calendarMinute = minute
            model.calendarWeekday = "7"
            model.calendarDay = "31"
            model.calendarMonth = "1"
            model.startInterval = "1"
            XCTAssertNil(model.validationMessage, minute)
        }

        model.calendarEnabled = false
        XCTAssertNil(model.builtDocument.startCalendarInterval)
    }

    func testScheduleWarning() throws {
        let warning = "StartInterval and StartCalendarInterval are both set; launchd runs the job on both schedules."
        let model = ServiceEditorViewModel(record: nil, privilegePolicy: PrivilegePolicy())
        model.startInterval = "60"
        model.calendarEnabled = true
        XCTAssertEqual(model.scheduleWarning, warning)

        model.calendarEnabled = false
        XCTAssertNil(model.scheduleWarning)
        model.calendarEnabled = true
        model.startInterval = ""
        XCTAssertNil(model.scheduleWarning)

        let advanced = ServiceEditorViewModel(
            record: try record { $0 = try LaunchdPlistCodec().decode(try fixtureData(named: "calendar-array-agent")) },
            privilegePolicy: PrivilegePolicy()
        )
        advanced.startInterval = "60"
        XCTAssertEqual(advanced.scheduleWarning, warning)
    }

    func testAdvancedFormsSurviveEditAndSave() throws {
        let data = try fixtureData(named: "calendar-array-agent")
        let codec = LaunchdPlistCodec()
        let model = ServiceEditorViewModel(record: try record { $0 = try codec.decode(data) }, privilegePolicy: PrivilegePolicy())
        XCTAssertTrue(model.isAdvanced("StartCalendarInterval"))
        XCTAssertTrue(model.isAdvanced("KeepAlive"))

        model.standardOutPath = "/tmp/out.log"
        model.workingDirectory = "/tmp"
        model.keepAlive = true
        model.calendarEnabled = true
        model.calendarHour = "5"

        let original = try XCTUnwrap(try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        let output = try XCTUnwrap(
            try PropertyListSerialization.propertyList(from: try codec.encode(model.builtDocument), format: nil) as? [String: Any]
        )
        XCTAssertEqual(propertyListDifferences(original["StartCalendarInterval"]!, output["StartCalendarInterval"] as Any), [])
        XCTAssertEqual(propertyListDifferences(original["KeepAlive"]!, output["KeepAlive"] as Any), [])
        XCTAssertEqual(output["StandardOutPath"] as? String, "/tmp/out.log")
        XCTAssertEqual(output["WorkingDirectory"] as? String, "/tmp")
    }

    // MARK: - Lifecycle (#8)

    func testLabelIsReadOnlyForExistingService() {
        let model = ServiceEditorViewModel(record: record { _ in }, privilegePolicy: PrivilegePolicy())

        XCTAssertFalse(model.isLabelEditable)
        model.label = "other"
        XCTAssertEqual(model.builtDocument.label, "com.example.test")
        XCTAssertTrue(ServiceEditorViewModel(record: nil, privilegePolicy: PrivilegePolicy()).isLabelEditable)
    }

    func testNewServiceRejectsInvalidLabel() {
        let model = ServiceEditorViewModel(record: nil, privilegePolicy: PrivilegePolicy())
        model.program = "/usr/bin/true"
        for label in ["bad label", "a/b", "x$"] {
            model.label = label
            XCTAssertEqual(model.validationMessage, "Label \"\(label)\" may contain only letters, numbers, periods, underscores and hyphens.")
            XCTAssertFalse(model.canSave)
        }
        model.label = "com.example.ok_1-2"
        XCTAssertNil(model.validationMessage)

        let existing = ServiceEditorViewModel(record: record { $0.label = "has space" }, privilegePolicy: PrivilegePolicy())
        XCTAssertNil(existing.validationMessage, "an existing record's label is not re-validated")
    }

    func testSaveNoteOnlyForExistingService() {
        XCTAssertEqual(
            ServiceEditorViewModel(record: record { _ in }, privilegePolicy: PrivilegePolicy()).saveNote,
            "If this service is loaded, Save reloads it so the change takes effect. An unloaded service is only written to disk."
        )
        XCTAssertNil(ServiceEditorViewModel(record: nil, privilegePolicy: PrivilegePolicy()).saveNote)
    }
}

private final class RecordingWorkspace: WorkspaceOpening {
    var revealed: [[URL]] = []
    var opened: [URL] = []
    var openResult = true

    func activateFileViewerSelecting(_ fileURLs: [URL]) { revealed.append(fileURLs) }

    func open(_ url: URL) -> Bool {
        opened.append(url)
        return openResult
    }
}

private func fixtureData(named name: String) throws -> Data {
    let url = try XCTUnwrap(Bundle(for: RecordingWorkspace.self).url(forResource: name, withExtension: "plist"))
    return try Data(contentsOf: url)
}
