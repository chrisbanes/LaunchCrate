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

        let report = DiagnosticsEngine(fileExists: { _ in false }).makeDiagnostics(document: document, runtime: .init(status: .failed, lastExitCode: 78, rawOutput: ""))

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
        let report = DiagnosticsEngine(fileExists: { _ in true }).makeDiagnostics(document: document, runtime: runtime)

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
        let report = DiagnosticsEngine(fileExists: { _ in true }).makeDiagnostics(document: document, runtime: runtime)

        XCTAssertEqual(report.summary, "Service needs attention")
        XCTAssertEqual(report.likelyCause, "launchctl reported an unhealthy state.")
    }
}
