import Foundation

struct ProcessOutput: Equatable {
    let status: Int32
    let stdout: String
    let stderr: String
}

protocol ProcessRunning {
    func run(_ executable: String, arguments: [String]) throws -> ProcessOutput
}

struct ProcessRunner: ProcessRunning {
    func run(_ executable: String, arguments: [String]) throws -> ProcessOutput {
        let process = Process()
        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.executableURL = URL(filePath: executable)
        process.arguments = arguments
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe
        try process.run()

        let stdoutData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
        let stderrData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        return ProcessOutput(
            status: process.terminationStatus,
            stdout: String(data: stdoutData, encoding: .utf8) ?? "",
            stderr: String(data: stderrData, encoding: .utf8) ?? ""
        )
    }
}
