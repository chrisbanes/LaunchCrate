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
}
