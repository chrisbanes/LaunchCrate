import Foundation
import os

protocol FileManaging {
    func contentsOfDirectory(atPath path: String) throws -> [String]
    func contents(atPath path: String) -> Data?
}

extension FileManager: FileManaging {}

struct ServiceDiscovery {
    let fileManager: FileManaging
    let codec: LaunchdPlistCodec
    private let logger = Logger(subsystem: "dev.launchcrate.app", category: "ServiceDiscovery")

    init(fileManager: FileManaging, codec: LaunchdPlistCodec) {
        self.fileManager = fileManager
        self.codec = codec
    }

    func discoverServices() throws -> [LaunchService] {
        try ServiceScope.allCases.flatMap { scope -> [LaunchService] in
            let directory = scope.plistDirectory.path()
            let files: [String]
            do {
                files = try fileManager.contentsOfDirectory(atPath: directory).filter { $0.hasSuffix(".plist") }.sorted()
            } catch {
                logger.warning("Skipping \(scope.rawValue) scope: unable to read \(directory): \(error.localizedDescription)")
                return []
            }
            return try files.compactMap { name -> LaunchService? in
                let fullPath = URL(filePath: directory).appending(path: name).path()
                guard let data = fileManager.contents(atPath: fullPath) else { return nil }
                let document = try codec.decode(data)
                return LaunchService(label: document.label, scope: scope, plistPath: fullPath, document: document)
            }
        }
    }
}
