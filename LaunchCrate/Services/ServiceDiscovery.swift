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
    private let logger = Logger(subsystem: "dev.launchcrate.app", category: "ServiceDiscovery")

    init(fileManager: FileManaging, codec: LaunchdPlistCodec) {
        self.fileManager = fileManager
        self.codec = codec
    }

    func discoverServices() throws -> [LaunchService] {
        ServiceScope.allCases.flatMap { scope -> [LaunchService] in
            let directory = scope.plistDirectory.path()
            let files: [String]
            do {
                files = try fileManager.contentsOfDirectory(atPath: directory).filter { $0.hasSuffix(".plist") }.sorted()
            } catch {
                logger.warning("Skipping \(scope.rawValue) scope: unable to read \(directory): \(error.localizedDescription)")
                return []
            }
            return files.compactMap { name -> LaunchService? in
                let fullPath = URL(filePath: directory).appending(path: name).path()
                guard let data = fileManager.contents(atPath: fullPath) else { return nil }
                let document: LaunchdPlistDocument
                do {
                    document = try codec.decode(data)
                } catch {
                    logger.warning("Skipping \(fullPath): \(error.localizedDescription)")
                    return nil
                }
                return LaunchService(label: document.label, scope: scope, plistPath: fullPath, document: document)
            }
        }
    }
}
