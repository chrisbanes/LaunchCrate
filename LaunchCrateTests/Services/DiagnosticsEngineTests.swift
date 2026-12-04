import XCTest
@testable import LaunchCrate

final class DiagnosticsEngineTests: XCTestCase {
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
