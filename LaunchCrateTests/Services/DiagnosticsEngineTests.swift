import XCTest
@testable import LaunchCrate

final class DiagnosticsEngineTests: XCTestCase {
    func testHasAnyExecuteBitIgnoresWhoOwnsTheFile() throws {
        let path = NSTemporaryDirectory() + UUID().uuidString
        FileManager.default.createFile(atPath: path, contents: Data())
        defer { try? FileManager.default.removeItem(atPath: path) }

        try FileManager.default.setAttributes([.posixPermissions: 0o744], ofItemAtPath: path)
        XCTAssertTrue(DiagnosticsEngine.hasAnyExecuteBit(atPath: path))
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: path)
        XCTAssertFalse(DiagnosticsEngine.hasAnyExecuteBit(atPath: path))
    }

    func testHasAnyExecuteBitFollowsSymlinks() throws {
        let target = NSTemporaryDirectory() + UUID().uuidString
        let link = NSTemporaryDirectory() + UUID().uuidString
        FileManager.default.createFile(atPath: target, contents: Data())
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: target)
        try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: target)
        defer {
            try? FileManager.default.removeItem(atPath: link)
            try? FileManager.default.removeItem(atPath: target)
        }

        XCTAssertFalse(DiagnosticsEngine.hasAnyExecuteBit(atPath: link))
        try FileManager.default.setAttributes([.posixPermissions: 0o744], ofItemAtPath: target)
        XCTAssertTrue(DiagnosticsEngine.hasAnyExecuteBit(atPath: link))
    }

    func testMissingExecutableProducesFriendlyCause() {
        let document = LaunchdPlistDocument(
            label: "com.example.failed",
            program: "/missing/tool",
            programArguments: [],
            runAtLoad: true,
            keepAlive: false,
            workingDirectory: nil,
            environmentVariables: [:],
            standardOutPath: nil,
            standardErrorPath: nil,
            startInterval: nil,
            unmappedValues: [:]
        )

        let report = DiagnosticsEngine(fileExists: { _ in false }, isExecutable: { _ in true }).makeDiagnostics(document: document, runtime: .init(status: .failed, lastExitCode: 78, rawOutput: ""))

        XCTAssertEqual(report.summary, "Service failed to start")
        XCTAssertEqual(report.likelyCause, "The configured executable path does not exist.")
    }

    func testHealthyServiceProducesHealthySummary() {
        let document = LaunchdPlistDocument(
            label: "com.example.ok",
            program: "/usr/bin/true",
            programArguments: ["/usr/bin/true"],
            runAtLoad: true,
            keepAlive: false,
            workingDirectory: nil,
            environmentVariables: [:],
            standardOutPath: nil,
            standardErrorPath: nil,
            startInterval: nil,
            unmappedValues: [:]
        )

        let runtime = ServiceRuntimeState(status: .running, rawOutput: "")
        let report = DiagnosticsEngine(fileExists: { _ in true }, isExecutable: { _ in true }).makeDiagnostics(document: document, runtime: runtime)

        XCTAssertEqual(report.summary, "Service is healthy")
        XCTAssertTrue(report.warnings.isEmpty)
    }

    func testUnhealthyServiceProducesAttentionSummary() {
        let document = LaunchdPlistDocument(
            label: "com.example.bad",
            program: "/usr/bin/false",
            programArguments: ["/usr/bin/false"],
            runAtLoad: true,
            keepAlive: false,
            workingDirectory: nil,
            environmentVariables: [:],
            standardOutPath: nil,
            standardErrorPath: nil,
            startInterval: nil,
            unmappedValues: [:]
        )

        let runtime = ServiceRuntimeState(status: .failed, lastExitCode: 78, rawOutput: "")
        let report = DiagnosticsEngine(fileExists: { _ in true }, isExecutable: { _ in true }).makeDiagnostics(document: document, runtime: runtime)

        XCTAssertEqual(report.summary, "Service needs attention")
        XCTAssertEqual(report.likelyCause, "The service exited with code 78 (EX_CONFIG: configuration error).")
    }

    func testNonExecutableProgramProducesFriendlyCause() {
        var checked: [String] = []
        let engine = DiagnosticsEngine(fileExists: { _ in true }, isExecutable: { checked.append($0); return false })

        let report = engine.makeDiagnostics(document: document(program: "/usr/local/bin/tool"), runtime: .init(status: .failed, lastExitCode: 126))

        XCTAssertEqual(report.summary, "Service failed to start")
        XCTAssertEqual(report.likelyCause, "The configured executable is not executable.")
        XCTAssertEqual(report.warnings, ["Run chmod +x /usr/local/bin/tool, or point the service at an executable file."])
        XCTAssertEqual(checked, ["/usr/local/bin/tool"])
    }

    func testMissingExecutableTakesPrecedenceOverExecutableBit() {
        let engine = DiagnosticsEngine(fileExists: { _ in false }, isExecutable: { _ in false })

        let report = engine.makeDiagnostics(document: document(program: "/usr/local/bin/tool"), runtime: .init(status: .failed))

        XCTAssertEqual(report.likelyCause, "The configured executable path does not exist.")
    }

    func testLogFilesReportConfiguredPathsAndExistence() {
        let doc = document(program: "/usr/bin/true", standardOutPath: "/tmp/out.log", standardErrorPath: "/tmp/err.log")
        let expected = [
            LogFile(title: "Standard output", path: "/tmp/out.log", exists: true),
            LogFile(title: "Standard error", path: "/tmp/err.log", exists: false),
        ]

        let running = DiagnosticsEngine(fileExists: { $0 == "/tmp/out.log" || $0 == "/usr/bin/true" }, isExecutable: { _ in true })
            .makeDiagnostics(document: doc, runtime: .init(status: .running))
        XCTAssertEqual(running.summary, "Service is healthy")
        XCTAssertEqual(running.logFiles, expected)

        let missingProgram = DiagnosticsEngine(fileExists: { $0 == "/tmp/out.log" }, isExecutable: { _ in true })
            .makeDiagnostics(document: doc, runtime: .init(status: .failed))
        XCTAssertEqual(missingProgram.likelyCause, "The configured executable path does not exist.")
        XCTAssertEqual(missingProgram.logFiles, expected)
    }

    func testLogFilesEmptyWhenNotConfigured() {
        let report = DiagnosticsEngine(fileExists: { _ in true }, isExecutable: { _ in true })
            .makeDiagnostics(document: document(program: "/usr/bin/true"), runtime: .init(status: .running))

        XCTAssertEqual(report.logFiles, [])
    }

    func testMalformedDiagnosticsShowLintError() {
        let report = DiagnosticsEngine(fileExists: { _ in true }, isExecutable: { _ in true }).makeMalformedDiagnostics(lintError: "(Close tag on line 10 does not match open tag array)")

        XCTAssertEqual(report.summary, "Malformed plist")
        XCTAssertEqual(report.likelyCause, "(Close tag on line 10 does not match open tag array)")
        XCTAssertEqual(report.warnings, ["This file can't be loaded, controlled or edited. Reveal it in Finder or move it to the Trash."])
        XCTAssertEqual(report.rawDetails, "(Close tag on line 10 does not match open tag array)")
    }

    func testSignalTerminationNamesTheSignal() {
        let runtime = ServiceRuntimeState(status: .failed, lastTerminatingSignal: "Terminated: 15")
        let report = DiagnosticsEngine(fileExists: { _ in true }, isExecutable: { _ in true }).makeDiagnostics(document: document(program: "/usr/bin/false"), runtime: runtime)

        XCTAssertEqual(report.likelyCause, "The service was terminated by SIGTERM (Terminated: 15).")
    }

    func testUnnamedExitCodeIsReported() {
        let runtime = ServiceRuntimeState(status: .failed, lastExitCode: 1)
        let report = DiagnosticsEngine(fileExists: { _ in true }, isExecutable: { _ in true }).makeDiagnostics(document: document(program: "/usr/bin/false"), runtime: runtime)

        XCTAssertEqual(report.likelyCause, "The service exited with code 1.")
    }
}

private func document(program: String, standardOutPath: String? = nil, standardErrorPath: String? = nil) -> LaunchdPlistDocument {
    LaunchdPlistDocument(
        label: "com.example.test", program: program, programArguments: [],
        runAtLoad: true, keepAlive: false, workingDirectory: nil, environmentVariables: [:],
        standardOutPath: standardOutPath, standardErrorPath: standardErrorPath, startInterval: nil, unmappedValues: [:]
    )
}
