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

    func testArgumentsRoundTripWithSpaces() {
        let document = LaunchdPlistDocument(
            label: "com.example.test",
            program: "/usr/bin/env",
            programArguments: ["/usr/bin/env", "swift", "run", "my tool"],
            runAtLoad: false,
            keepAlive: false,
            workingDirectory: nil,
            environmentVariables: [:],
            standardOutPath: nil,
            standardErrorPath: nil,
            startInterval: nil,
            unmappedValues: [:]
        )
        let record = LaunchService(label: "com.example.test", scope: .userAgent, plistPath: "/tmp/test.plist", document: document).with(
            runtime: .init(isLoaded: false, isEnabled: true, lastExitCode: nil, rawOutput: "", health: .unknown),
            diagnostics: .init(summary: "", likelyCause: "", warnings: [], rawDetails: ""),
            canEdit: true,
            canControl: true
        )
        let model = ServiceEditorViewModel(record: record, privilegePolicy: PrivilegePolicy())

        XCTAssertTrue(model.arguments.contains("\"my tool\""))
        XCTAssertEqual(model.builtDocument.programArguments, ["/usr/bin/env", "swift", "run", "my tool"])
    }

    func testArgumentsHandlesEscapedQuotes() {
        let model = ServiceEditorViewModel(record: nil, privilegePolicy: PrivilegePolicy())
        model.label = "test"
        model.program = "/usr/bin/true"
        model.arguments = #"arg1 "arg two" 'arg three' arg\"four"#

        XCTAssertEqual(model.builtDocument.programArguments, ["arg1", "arg two", "arg three", "arg\"four"])
    }

    func testStartIntervalPreservedFromExistingRecord() {
        let document = LaunchdPlistDocument(
            label: "com.example.scheduled",
            program: "/usr/bin/true",
            programArguments: ["/usr/bin/true"],
            runAtLoad: false,
            keepAlive: false,
            workingDirectory: nil,
            environmentVariables: [:],
            standardOutPath: nil,
            standardErrorPath: nil,
            startInterval: 300,
            unmappedValues: [:]
        )
        let record = LaunchService(label: "com.example.scheduled", scope: .userAgent, plistPath: "/tmp/test.plist", document: document).with(
            runtime: .init(isLoaded: false, isEnabled: true, lastExitCode: nil, rawOutput: "", health: .unknown),
            diagnostics: .init(summary: "", likelyCause: "", warnings: [], rawDetails: ""),
            canEdit: true,
            canControl: true
        )
        let model = ServiceEditorViewModel(record: record, privilegePolicy: PrivilegePolicy())

        XCTAssertEqual(model.builtDocument.startInterval, 300)
    }
}
