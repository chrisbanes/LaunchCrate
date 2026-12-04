import XCTest
@testable import LaunchCrate

final class AppModelTests: XCTestCase {
    private func mockRepository(services: [LaunchService] = []) -> LaunchdRepository {
        LaunchdRepository(
            discovery: .mock(services: services),
            launchctl: LaunchctlClient(processRunner: FixtureProcessRunner()),
            diagnostics: DiagnosticsEngine(fileExists: { _ in true }, isExecutable: { _ in true }),
            privilegePolicy: PrivilegePolicy()
        )
    }

    func testDefaultsSelectAllServicesAndHideAdvancedFields() {
        let model = AppModel(repository: mockRepository(), preferencesStore: InMemoryPreferencesStore())

        XCTAssertEqual(model.sidebarSelection, .allServices)
        XCTAssertFalse(model.preferences.showAdvancedFields)
    }

    func testRefreshPreservesSelectedRecord() async throws {
        let services = mockServices(["com.example.keep", "com.example.other"])
        let model = AppModel(repository: mockRepository(services: services), preferencesStore: InMemoryPreferencesStore())

        try await model.refresh()
        XCTAssertEqual(model.listViewModel.records.count, 2)

        let secondRecord = model.listViewModel.records[1]
        model.selectRecord(secondRecord)

        try await model.refresh()

        XCTAssertEqual(model.selectedRecord?.id, secondRecord.id)
    }

    func testCreateRejectsPathTraversal() {
        XCTAssertThrowsError(try mockRepository().createUserService(mockDocument(label: "../evil"))) {
            XCTAssertEqual($0 as? ServiceLifecycleError, .invalidLabel("../evil"))
        }
    }

    // MARK: - Create, save and delete

    private func lifecycleModel(_ labels: [String], loaded: Bool = false) -> (AppModel, MockDiscoveryFileManager, FixtureProcessRunner) {
        let files = MockDiscoveryFileManager(services: mockServices(labels))
        let runner = FixtureProcessRunner(printFixture: loaded ? ("launchctl-print-idle-exit0", 0) : ("launchctl-print-not-found", 113))
        let repository = LaunchdRepository(
            discovery: .mock(files),
            launchctl: LaunchctlClient(processRunner: runner),
            diagnostics: DiagnosticsEngine(fileExists: { _ in true }, isExecutable: { _ in true }),
            privilegePolicy: PrivilegePolicy()
        )
        return (AppModel(repository: repository, preferencesStore: InMemoryPreferencesStore()), files, runner)
    }

    func testCreateSelectsNewService() async throws {
        let (model, _, _) = lifecycleModel(["com.example.a"])
        try await model.refresh()
        model.selectRecord(model.listViewModel.records[0])

        try await model.createService(mockDocument(label: "com.example.new"))

        XCTAssertTrue(model.listViewModel.records.contains { $0.id == "userAgent:com.example.new" })
        XCTAssertEqual(model.selectedRecord?.id, "userAgent:com.example.new")
        XCTAssertEqual(model.inspectorViewModel?.record.id, "userAgent:com.example.new")
    }

    func testCreateFailureKeepsSelectionAndThrows() async throws {
        let (model, _, _) = lifecycleModel(["com.example.a", "com.example.b"], loaded: true)
        try await model.refresh()
        model.selectRecord(model.listViewModel.records[1])

        do {
            try await model.createService(mockDocument(label: "com.example.new"))
            XCTFail("expected labelInUse")
        } catch {
            XCTAssertEqual(error as? ServiceLifecycleError, .labelInUse("com.example.new"))
        }
        XCTAssertEqual(model.selectedRecord?.id, "userAgent:com.example.b")
    }

    func testSaveKeepsSelectionAndRefreshes() async throws {
        let (model, _, _) = lifecycleModel(["com.example.a", "com.example.b"])
        try await model.refresh()
        let record = model.listViewModel.records[1]
        model.selectRecord(record)
        var document = record.document
        document.programArguments = ["/bin/echo", "saved"]

        try await model.saveService(record, document: document)

        XCTAssertEqual(model.selectedRecord?.id, record.id)
        XCTAssertEqual(model.selectedRecord?.document.programArguments, ["/bin/echo", "saved"])
    }

    func testDeleteRemovesServiceAndSelectsFirst() async throws {
        let (model, _, _) = lifecycleModel(["com.example.a", "com.example.b"])
        try await model.refresh()
        let record = model.listViewModel.records[1]
        model.selectRecord(record)

        try await model.deleteService(record)

        XCTAssertEqual(model.listViewModel.records.map(\.id), ["userAgent:com.example.a"])
        XCTAssertEqual(model.selectedRecord?.id, "userAgent:com.example.a")
    }

    func testSaveRefreshesEvenWhenReloadFails() async throws {
        let (model, files, runner) = lifecycleModel(["com.example.a"], loaded: true)
        runner.subcommandOutputs["bootstrap"] = ProcessOutput(status: 5, stdout: "", stderr: "Bootstrap failed: 5: Input/output error")
        try await model.refresh()
        let record = model.listViewModel.records[0]
        var document = record.document
        document.programArguments = ["/bin/echo", "saved"]

        do {
            try await model.saveService(record, document: document)
            XCTFail("expected bootstrap failure")
        } catch {
            XCTAssertTrue((error as? PlistWrittenError)?.underlying is LaunchctlError)
        }
        XCTAssertEqual(model.selectedRecord?.document.programArguments, ["/bin/echo", "saved"])
        XCTAssertEqual(try LaunchdPlistCodec().decode(XCTUnwrap(files.files[record.plistPath])).programArguments, ["/bin/echo", "saved"])
    }

    func testCreateSelectsNewServiceEvenWhenLoadFails() async throws {
        let (model, files, runner) = lifecycleModel(["com.example.a", "com.example.b"])
        runner.subcommandOutputs["bootstrap"] = ProcessOutput(status: 5, stdout: "", stderr: "Bootstrap failed: 5: Input/output error")
        try await model.refresh()
        model.selectRecord(model.listViewModel.records[1])

        do {
            try await model.createService(mockDocument(label: "com.example.new"))
            XCTFail("expected bootstrap failure")
        } catch {
            XCTAssertTrue((error as? PlistWrittenError)?.underlying is LaunchctlError)
        }
        XCTAssertEqual(files.writes.count, 1)
        XCTAssertEqual(model.selectedRecord?.id, "userAgent:com.example.new")
    }

    func testOperationErrorWinsOverRefreshError() async throws {
        let (model, _, runner) = lifecycleModel(["com.example.a"])
        runner.printFixture = ("launchctl-print-not-found", 5) // refresh's status call fails
        let local = sampleRecord(label: "com.example.local", scope: .localAgent)

        do {
            try await model.saveService(local, document: local.document)
            XCTFail("expected notEditable")
        } catch {
            XCTAssertEqual(error as? ServiceLifecycleError, .notEditable)
        }
    }

    func testRefreshFailureAfterSuccessfulCreateIsPlistWrittenError() async throws {
        let (model, files, runner) = lifecycleModel(["com.example.a"])
        try await model.refresh()
        runner.subcommandOutputs["print-disabled"] = ProcessOutput(status: 5, stdout: "", stderr: "print-disabled failed")

        do {
            try await model.createService(mockDocument(label: "com.example.new"))
            XCTFail("expected refresh failure")
        } catch {
            XCTAssertEqual(((error as? PlistWrittenError)?.underlying as? LaunchctlError)?.arguments.first, "print-disabled")
        }
        XCTAssertEqual(files.writes.count, 1)
        // Reported as the refresh failure it is, not as a failed create.
        XCTAssertEqual(model.errorMessage?.hasPrefix("launchctl print-disabled"), true, model.errorMessage ?? "nil")
        XCTAssertNil(model.inspectorViewModel?.actionFailure)
    }

    // MARK: - Refresh after actions and the inspector banner

    private let restartFailure = LaunchctlError(arguments: ["kickstart", "-k", "gui/1/x"], exitCode: 113, stderr: "")

    func testRefreshKeepsInspectorAndBannerForSameSelection() async throws {
        let (model, _, runner) = lifecycleModel(["com.example.a", "com.example.b"], loaded: true)
        runner.printFixture = ("launchctl-print-running", 0)
        try await model.refresh()
        model.selectRecord(model.listViewModel.records[1])
        let inspector = try XCTUnwrap(model.inspectorViewModel)
        inspector.reportFailure(restartFailure, verb: "restart")
        runner.printFixture = ("launchctl-print-failed-exit78", 0)

        try await model.refresh()

        XCTAssertTrue(model.inspectorViewModel === inspector)
        XCTAssertEqual(inspector.actionFailure?.summary, "Couldn't restart: service not found in your session")
        XCTAssertEqual(inspector.record.id, "userAgent:com.example.b")
        XCTAssertEqual(inspector.record.runtime.status, .failed)
        XCTAssertEqual(model.selectedRecord?.runtime.status, .failed)

        model.selectRecord(model.listViewModel.records[0])

        XCTAssertFalse(model.inspectorViewModel === inspector)
        XCTAssertNil(model.inspectorViewModel?.actionFailure)
    }

    func testPerformRunsLaunchctlOnMainThread() async throws {
        let (model, _, runner) = lifecycleModel(["com.example.a"], loaded: true)
        try await model.refresh()
        model.selectRecord(model.listViewModel.records[0])
        let callsBefore = runner.calls.count

        await model.perform(.restart)

        let index = try XCTUnwrap(runner.calls[callsBefore...].firstIndex { $0.first == "kickstart" })
        XCTAssertTrue(runner.onMainThread[index])
    }

    func testPerformRefreshesListAndInspector() async throws {
        let (model, _, runner) = lifecycleModel(["com.example.a", "com.example.b"], loaded: true)
        runner.printFixture = ("launchctl-print-running", 0)
        try await model.refresh()
        model.selectRecord(model.listViewModel.records[1])
        runner.printFixture = ("launchctl-print-failed-exit78", 0)
        let callsBefore = runner.calls.count

        await model.perform(.restart)

        let calls = Array(runner.calls[callsBefore...])
        XCTAssertEqual(calls.first, ["kickstart", "-k", "gui/\(getuid())/com.example.b"])
        XCTAssertTrue(calls.dropFirst().contains { $0.first == "print" })
        XCTAssertEqual(model.selectedRecord?.runtime.status, .failed)
        XCTAssertEqual(model.listViewModel.records.first { $0.id == "userAgent:com.example.b" }?.runtime.status, .failed)
        XCTAssertEqual(model.inspectorViewModel?.record.runtime.status, .failed)
        XCTAssertNil(model.inspectorViewModel?.actionFailure)
    }

    func testPerformFailureShowsBannerAndStillRefreshes() async throws {
        let (model, _, runner) = lifecycleModel(["com.example.a", "com.example.b"], loaded: true)
        runner.subcommandOutputs["kickstart"] = ProcessOutput(status: 113, stdout: "", stderr: try launchctlFixture("launchctl-kickstart-not-found"))
        try await model.refresh()
        model.selectRecord(model.listViewModel.records[1])
        let callsBefore = runner.calls.count

        await model.perform(.restart)

        let calls = Array(runner.calls[callsBefore...])
        XCTAssertEqual(calls.first?.first, "kickstart")
        XCTAssertTrue(calls.dropFirst().contains { $0.first == "print" })
        XCTAssertEqual(model.inspectorViewModel?.actionFailure?.summary, "Couldn't restart: service not found in your session")
        XCTAssertNil(model.errorMessage)
        XCTAssertEqual(model.selectedRecord?.id, "userAgent:com.example.b")
    }

    func testPerformSuccessClearsEarlierBanner() async throws {
        let (model, _, runner) = lifecycleModel(["com.example.a", "com.example.b"], loaded: true)
        runner.subcommandOutputs["kickstart"] = ProcessOutput(status: 113, stdout: "", stderr: try launchctlFixture("launchctl-kickstart-not-found"))
        try await model.refresh()
        model.selectRecord(model.listViewModel.records[1])
        await model.perform(.restart)
        XCTAssertNotNil(model.inspectorViewModel?.actionFailure)

        runner.subcommandOutputs["kickstart"] = nil
        await model.perform(.restart)

        XCTAssertNil(model.inspectorViewModel?.actionFailure)
    }

    func testDismissClearsBanner() async throws {
        let (model, _, runner) = lifecycleModel(["com.example.a", "com.example.b"], loaded: true)
        runner.subcommandOutputs["kickstart"] = ProcessOutput(status: 113, stdout: "", stderr: try launchctlFixture("launchctl-kickstart-not-found"))
        try await model.refresh()
        model.selectRecord(model.listViewModel.records[1])
        await model.perform(.restart)
        XCTAssertNotNil(model.inspectorViewModel?.actionFailure)

        model.inspectorViewModel?.clearActionFailure()

        XCTAssertNil(model.inspectorViewModel?.actionFailure)
    }

    func testPerformFailureSurvivesServiceDisappearingOnRefresh() async throws {
        let (model, files, runner) = lifecycleModel(["com.example.a", "com.example.b"], loaded: true)
        runner.subcommandOutputs["kickstart"] = ProcessOutput(status: 113, stdout: "", stderr: try launchctlFixture("launchctl-kickstart-not-found"))
        try await model.refresh()
        let record = model.listViewModel.records[1]
        model.selectRecord(record)
        _ = try files.trashItem(at: URL(filePath: record.plistPath))

        await model.perform(.restart)

        XCTAssertEqual(model.errorMessage, "Couldn't restart: service not found in your session")
        XCTAssertFalse(model.listViewModel.records.contains { $0.id == record.id })
    }

    func testSaveFailureReportsOnInspector() async throws {
        let (model, _, runner) = lifecycleModel(["com.example.a"], loaded: true)
        runner.subcommandOutputs["bootstrap"] = ProcessOutput(status: 5, stdout: "", stderr: "Bootstrap failed: 5: Input/output error")
        try await model.refresh()
        let record = model.listViewModel.records[0]
        model.selectRecord(record)

        do {
            try await model.saveService(record, document: record.document)
            XCTFail("expected bootstrap failure")
        } catch {}

        let failure = try XCTUnwrap(model.inspectorViewModel?.actionFailure)
        XCTAssertEqual(failure.summary, "Couldn't save: launchd reported an input/output error")
        XCTAssertEqual(failure.details?.arguments.first, "bootstrap")
        XCTAssertNil(model.errorMessage)
    }

    func testSuccessfulSaveClearsBanner() async throws {
        let (model, _, _) = lifecycleModel(["com.example.a"])
        try await model.refresh()
        let record = model.listViewModel.records[0]
        model.selectRecord(record)
        model.inspectorViewModel?.reportFailure(restartFailure, verb: "restart")

        try await model.saveService(record, document: record.document)

        XCTAssertNotNil(model.inspectorViewModel)
        XCTAssertNil(model.inspectorViewModel?.actionFailure)
    }

    func testCreateValidationFailureUsesWindowBanner() async throws {
        let (model, _, _) = lifecycleModel(["com.example.a"])
        try await model.refresh()
        model.selectRecord(model.listViewModel.records[0])

        do {
            try await model.createService(mockDocument(label: "bad label"))
            XCTFail("expected invalidLabel")
        } catch {}

        XCTAssertTrue(model.errorMessage?.hasPrefix("Couldn't create: Label") == true, model.errorMessage ?? "nil")
        XCTAssertEqual(model.selectedRecord?.id, "userAgent:com.example.a")
        XCTAssertNil(model.inspectorViewModel?.actionFailure)
    }

    func testDeleteFailureReportsOnThatInspector() async throws {
        let (model, _, runner) = lifecycleModel(["com.example.a", "com.example.b"], loaded: true)
        runner.subcommandOutputs["bootout"] = ProcessOutput(status: 1, stdout: "", stderr: "Boot-out failed: 1: Operation not permitted")
        try await model.refresh()
        let record = model.listViewModel.records[1]
        model.selectRecord(record)

        do {
            try await model.deleteService(record)
            XCTFail("expected bootout failure")
        } catch {}

        XCTAssertEqual(model.selectedRecord?.id, record.id)
        XCTAssertEqual(model.inspectorViewModel?.actionFailure?.summary, "Couldn't delete: permission denied")
        XCTAssertNil(model.errorMessage)
    }

    func testSuccessfulSaveWithFailedRefreshClearsEarlierBanner() async throws {
        let (model, _, runner) = lifecycleModel(["com.example.a"])
        try await model.refresh()
        let record = model.listViewModel.records[0]
        model.selectRecord(record)
        model.inspectorViewModel?.reportFailure(restartFailure, verb: "save")
        runner.subcommandOutputs["print-disabled"] = ProcessOutput(status: 5, stdout: "", stderr: "print-disabled failed")

        do {
            try await model.saveService(record, document: record.document)
            XCTFail("expected refresh failure")
        } catch {
            XCTAssertTrue(error is PlistWrittenError)
        }

        XCTAssertNil(model.inspectorViewModel?.actionFailure)
        XCTAssertNotNil(model.errorMessage)
    }
}
