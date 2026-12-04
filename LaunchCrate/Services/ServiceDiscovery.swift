import Foundation
import os

protocol FileManaging {
    func contentsOfDirectory(atPath path: String) throws -> [String]
    func contents(atPath path: String) -> Data?
    func fileExists(atPath path: String) -> Bool
    func write(_ data: Data, toFile path: String) throws
    /// Moves the item to the Trash and returns its URL there.
    @discardableResult func trashItem(at url: URL) throws -> URL?
}

extension FileManager: FileManaging {
    func write(_ data: Data, toFile path: String) throws {
        try data.write(to: URL(filePath: path), options: .atomic)
    }

    @discardableResult func trashItem(at url: URL) throws -> URL? {
        var resultingURL: NSURL?
        try trashItem(at: url, resultingItemURL: &resultingURL)
        return resultingURL as URL?
    }
}

struct ServiceDiscovery {
    let fileManager: FileManaging
    let codec: LaunchdPlistCodec
    let processRunner: ProcessRunning
    private let logger = Logger(subsystem: "dev.launchcrate.app", category: "ServiceDiscovery")

    init(fileManager: FileManaging, codec: LaunchdPlistCodec, processRunner: ProcessRunning = ProcessRunner()) {
        self.fileManager = fileManager
        self.codec = codec
        self.processRunner = processRunner
    }

    func discoverServices() throws -> [LaunchService] {
        ServiceScope.allCases.flatMap { scope -> [LaunchService] in
            let directory = scope.plistDirectory.path(percentEncoded: false)
            let files: [String]
            do {
                files = try fileManager.contentsOfDirectory(atPath: directory).filter { $0.hasSuffix(".plist") }.sorted()
            } catch {
                logger.warning("Skipping \(scope.rawValue) scope: unable to read \(directory): \(error.localizedDescription)")
                return []
            }
            return files.map { name -> LaunchService in
                let fullPath = URL(filePath: directory).appending(path: name).path(percentEncoded: false)
                guard let data = fileManager.contents(atPath: fullPath) else {
                    return malformedService(name: name, scope: scope, path: fullPath, error: "Couldn't read \(fullPath).")
                }
                do {
                    let document = try codec.decode(data)
                    return LaunchService(label: document.label, scope: scope, plistPath: fullPath, document: document)
                } catch {
                    let codecMessage = if case DecodingError.dataCorrupted(let context) = error { context.debugDescription } else { error.localizedDescription }
                    return malformedService(name: name, scope: scope, path: fullPath, error: lintMessage(forPlistAt: fullPath) ?? codecMessage)
                }
            }
        }
    }

    /// The `plutil -lint` error for the file, without its leading path; nil when it lints clean or plutil can't run.
    func lintMessage(forPlistAt path: String) -> String? {
        guard let output = try? processRunner.run("/usr/bin/plutil", arguments: ["-lint", path]), output.status != 0 else { return nil }
        var message = (output.stderr.isEmpty ? output.stdout : output.stderr).trimmingCharacters(in: .whitespacesAndNewlines)
        if message.hasPrefix("\(path): ") { message.removeFirst(path.count + 2) }
        return message.isEmpty ? nil : message
    }

    /// The file name stands in for the label, keeping the id apart from parsed services unless a label itself ends in `.plist`.
    private func malformedService(name: String, scope: ServiceScope, path: String, error: String) -> LaunchService {
        let document = LaunchdPlistDocument(
            label: name, program: nil, programArguments: [], runAtLoad: false, keepAlive: false, workingDirectory: nil,
            environmentVariables: [:], standardOutPath: nil, standardErrorPath: nil, startInterval: nil, unmappedValues: [:]
        )
        return LaunchService(label: name, scope: scope, plistPath: path, document: document, lintError: error)
    }
}
