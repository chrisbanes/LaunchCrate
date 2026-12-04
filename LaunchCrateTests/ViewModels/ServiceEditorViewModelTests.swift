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

    private func record(editing edit: (inout LaunchdPlistDocument) -> Void) -> LaunchServiceRecord {
        let base = sampleRecord(label: "com.example.test")
        var document = base.document
        edit(&document)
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
