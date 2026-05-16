import Foundation

protocol FileManaging {
    func contentsOfDirectory(atPath path: String) throws -> [String]
    func contents(atPath path: String) -> Data?
}

extension FileManager: FileManaging {}

struct ServiceDiscovery {
    var fileManager: FileManaging = FileManager.default
    var codec: LaunchdPlistCodec

    func discoverServices() throws -> [LaunchService] {
        try ServiceScope.allCases.flatMap { scope -> [LaunchService] in
            let directory = scope.plistDirectory.path()
            let files = try (fileManager.contentsOfDirectory(atPath: directory)).filter { $0.hasSuffix(".plist") }.sorted()

            return try files.compactMap { name -> LaunchService? in
                let fullPath = name.hasPrefix("/") ? name : URL(filePath: directory).appending(path: name).path()
                guard let data = fileManager.contents(atPath: fullPath) else { return nil }
                let document = try codec.decode(data)
                return LaunchService(label: document.label, scope: scope, plistPath: fullPath, document: document)
            }
        }
    }
}

final class FakeFileManager: FileManaging {
    let filesByDirectory: [String: [String]]
    let dataByFile: [String: Data]

    init(filesByDirectory: [String: [String]], dataByFile: [String: Data]) {
        self.filesByDirectory = filesByDirectory
        self.dataByFile = dataByFile
    }

    func contentsOfDirectory(atPath path: String) throws -> [String] {
        filesByDirectory[path, default: []]
    }

    func contents(atPath path: String) -> Data? {
        dataByFile[path]
    }
}
