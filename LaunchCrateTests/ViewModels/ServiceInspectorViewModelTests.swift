import XCTest
@testable import LaunchCrate

final class ServiceInspectorViewModelTests: XCTestCase {
    func testWarningBannerAppearsWhenControlIsUnavailable() {
        let record = sampleRecord(label: "com.example.daemon", scope: .systemDaemon, status: .failed, canEdit: false, canControl: false)
        let model = ServiceInspectorViewModel(record: record)

        XCTAssertEqual(model.warningBanner, "Control actions are unavailable for this scope until privileged support is implemented.")
    }

    func testPerformThrowsWhenControlIsUnavailable() {
        let record = sampleRecord(label: "com.example.daemon", scope: .systemDaemon, status: .failed, canEdit: false, canControl: false)
        let model = ServiceInspectorViewModel(record: record)

        XCTAssertThrowsError(try model.perform(.start))
        XCTAssertThrowsError(try model.perform(.stop))
        XCTAssertThrowsError(try model.perform(.restart))
        XCTAssertThrowsError(try model.perform(.enable))
        XCTAssertThrowsError(try model.perform(.disable))
    }

    func testPerformRethrowsLaunchctlError() throws {
        // Opaque stderr: the view model only passes the error through.
        let stderr = try launchctlFixture("launchctl-kickstart-not-found")
        let runner = FixtureProcessRunner()
        runner.subcommandOutputs["bootout"] = ProcessOutput(status: 113, stdout: "", stderr: stderr)
        let record = sampleRecord(label: "com.example.user")
        let model = ServiceInspectorViewModel(record: record, launchctl: LaunchctlClient(processRunner: runner))

        XCTAssertThrowsError(try model.perform(.stop)) { error in
            XCTAssertEqual(error as? LaunchctlError, LaunchctlError(arguments: ["bootout", "gui/\(getuid())/com.example.user"], exitCode: 113, stderr: stderr))
        }
    }

    func testDeleteConfirmationNamesLabelAndPath() {
        XCTAssertEqual(
            ServiceInspectorViewModel(record: sampleRecord(label: "com.example.test")).deleteConfirmationMessage,
            "com.example.test will be unloaded and /tmp/com.example.test.plist moved to the Trash."
        )
    }

    func testMalformedRecordShowsUnparseableBanner() {
        let model = ServiceInspectorViewModel(record: sampleRecord(label: "bad.plist", canEdit: false, canControl: false, lintError: "x"))

        XCTAssertEqual(model.warningBanner, "This plist can't be parsed, so it can't be controlled or edited.")
    }

    func testOpenLogOpensConfiguredFile() {
        let workspace = RecordingWorkspace()
        let model = ServiceInspectorViewModel(record: sampleRecord(label: "com.example.user"), workspace: workspace)

        model.openLog(LogFile(title: "Standard output", path: "/tmp/out.log", exists: true))

        XCTAssertEqual(workspace.opened, [URL(filePath: "/tmp/out.log")])
        XCTAssertNil(model.fileActionError)
    }

    func testOpenLogReportsFailure() {
        let workspace = RecordingWorkspace()
        workspace.openResult = false
        let model = ServiceInspectorViewModel(record: sampleRecord(label: "com.example.user"), workspace: workspace)
        let log = LogFile(title: "Standard output", path: "/tmp/out.log", exists: true)

        model.openLog(log)
        XCTAssertEqual(model.fileActionError, "Couldn't open /tmp/out.log.")

        workspace.openResult = true
        model.openLog(log)
        XCTAssertNil(model.fileActionError)
    }

    func testRevealInFinderSelectsPlist() {
        let workspace = RecordingWorkspace()
        let model = ServiceInspectorViewModel(record: sampleRecord(label: "bad", canEdit: false, canControl: false, lintError: "x"), workspace: workspace)

        model.revealInFinder()

        XCTAssertEqual(workspace.revealed, [[URL(filePath: "/tmp/bad.plist")]])
    }

    func testCanDeleteMalformedUserAgentOnly() {
        XCTAssertTrue(ServiceInspectorViewModel(record: sampleRecord(label: "bad", canEdit: false, canControl: false, lintError: "x")).canDelete)
        XCTAssertFalse(ServiceInspectorViewModel(record: sampleRecord(label: "bad", scope: .localAgent, canEdit: false, canControl: false, lintError: "x")).canDelete)
        XCTAssertTrue(ServiceInspectorViewModel(record: sampleRecord(label: "com.example.test")).canDelete)
        XCTAssertFalse(ServiceInspectorViewModel(record: sampleRecord(label: "com.example.daemon", scope: .systemDaemon, canEdit: false, canControl: false)).canDelete)
    }

    func testMalformedDeleteConfirmationNamesOnlyThePath() {
        let model = ServiceInspectorViewModel(record: sampleRecord(label: "bad", canEdit: false, canControl: false, lintError: "x"))

        XCTAssertEqual(model.deleteConfirmationMessage, "/tmp/bad.plist will be moved to the Trash.")
    }

    // MARK: - Action banner

    private let target = "gui/\(getuid())/com.example.user"

    private func failingRestartModel() throws -> (ServiceInspectorViewModel, FixtureProcessRunner) {
        let runner = FixtureProcessRunner()
        runner.subcommandOutputs["kickstart"] = ProcessOutput(status: 113, stdout: "", stderr: try launchctlFixture("launchctl-kickstart-not-found"))
        let model = ServiceInspectorViewModel(record: sampleRecord(label: "com.example.user"), launchctl: LaunchctlClient(processRunner: runner))
        return (model, runner)
    }

    func testFailedActionSetsBanner() throws {
        let (model, _) = try failingRestartModel()

        model.run(.restart)

        XCTAssertEqual(model.actionFailure?.summary, "Couldn't restart: service not found in your session")
        XCTAssertEqual(model.actionFailure?.details?.arguments, ["kickstart", "-k", target])
    }

    func testDismissClearsBanner() throws {
        let (model, _) = try failingRestartModel()
        model.run(.restart)
        XCTAssertNotNil(model.actionFailure)

        model.clearActionFailure()

        XCTAssertNil(model.actionFailure)
    }

    func testNextSuccessfulActionClearsBanner() throws {
        let (model, runner) = try failingRestartModel()
        model.run(.restart)
        XCTAssertNotNil(model.actionFailure)

        runner.subcommandOutputs["kickstart"] = nil
        model.run(.restart)

        XCTAssertNil(model.actionFailure)
    }

    func testUnavailableControlSetsBannerWithoutDetails() {
        let record = sampleRecord(label: "com.example.daemon", scope: .systemDaemon, status: .failed, canEdit: false, canControl: false)
        let model = ServiceInspectorViewModel(record: record)

        model.run(.start)

        XCTAssertEqual(model.actionFailure?.summary, "Couldn't start: Control actions are unavailable for this scope.")
        XCTAssertNil(model.actionFailure?.details)
    }

    func testReportFailureSetsBanner() {
        let model = ServiceInspectorViewModel(record: sampleRecord(label: "com.example.user"))

        model.reportFailure(LaunchctlError(arguments: ["bootstrap", "gui/1", "/tmp/x.plist"], exitCode: 5, stderr: "Bootstrap failed: 5"), verb: "save")

        XCTAssertEqual(model.actionFailure?.summary, "Couldn't save: launchd reported an input/output error")
    }
}
