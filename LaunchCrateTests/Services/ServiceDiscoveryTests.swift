import XCTest
@testable import LaunchCrate

private final class FakeFileManager: FileManaging {
    let filesByDirectory: [String: [String]]
    let dataByFile: [String: Data]
    let inaccessibleDirectories: Set<String>

    init(filesByDirectory: [String: [String]], dataByFile: [String: Data], inaccessibleDirectories: Set<String> = []) {
        self.filesByDirectory = filesByDirectory
        self.dataByFile = dataByFile
        self.inaccessibleDirectories = inaccessibleDirectories
    }

    func contentsOfDirectory(atPath path: String) throws -> [String] {
        if inaccessibleDirectories.contains(path) {
            throw NSError(domain: "FakeFileManager", code: 13, userInfo: [NSLocalizedDescriptionKey: "Permission denied"])
        }
        return filesByDirectory[path, default: []].map { URL(filePath: $0).lastPathComponent }
    }

    func contents(atPath path: String) -> Data? {
        dataByFile[path]
    }

    func fileExists(atPath path: String) -> Bool { dataByFile[path] != nil }
    func write(_ data: Data, toFile path: String) throws { XCTFail("discovery never writes") }
    func trashItem(at url: URL) throws -> URL? { XCTFail("discovery never trashes"); return nil }
}

final class ServiceDiscoveryTests: XCTestCase {
    func testDiscoverReturnsKnownScopesAndLabels() throws {
        let userDir = ServiceScope.userAgent.plistDirectory.path()
        let localDir = ServiceScope.localAgent.plistDirectory.path()
        let systemDir = ServiceScope.systemDaemon.plistDirectory.path()

        let fileManager = FakeFileManager(
            filesByDirectory: [
                userDir: ["com.example.user.plist"],
                localDir: ["com.example.shared.plist"],
                systemDir: ["com.example.daemon.plist"]
            ],
            dataByFile: [
                "\(userDir)/com.example.user.plist": validPlistData(label: "com.example.user"),
                "\(localDir)/com.example.shared.plist": validPlistData(label: "com.example.shared"),
                "\(systemDir)/com.example.daemon.plist": validPlistData(label: "com.example.daemon")
            ]
        )

        let services = try ServiceDiscovery(fileManager: fileManager, codec: LaunchdPlistCodec()).discoverServices()

        XCTAssertEqual(services.map(\.scope), [.userAgent, .localAgent, .systemDaemon])
        XCTAssertEqual(services.map(\.label), ["com.example.user", "com.example.shared", "com.example.daemon"])
    }

    func testDiscoverSkipsUndecodablePlist() throws {
        let userDir = ServiceScope.userAgent.plistDirectory.path()
        let fileManager = FakeFileManager(
            filesByDirectory: [userDir: ["bad.plist", "com.example.good.plist"]],
            dataByFile: [
                "\(userDir)/bad.plist": validPlistData(label: ""),
                "\(userDir)/com.example.good.plist": validPlistData(label: "com.example.good")
            ]
        )

        let services = try ServiceDiscovery(fileManager: fileManager, codec: LaunchdPlistCodec()).discoverServices()

        XCTAssertEqual(services.map(\.label), ["com.example.good"])
    }

    func testDiscoverSkipsInaccessibleDirectory() throws {
        let userDir = ServiceScope.userAgent.plistDirectory.path()
        let fileManager = FakeFileManager(
            filesByDirectory: [
                userDir: ["com.example.user.plist"]
            ],
            dataByFile: [
                "\(userDir)/com.example.user.plist": validPlistData(label: "com.example.user")
            ],
            inaccessibleDirectories: [ServiceScope.localAgent.plistDirectory.path(), ServiceScope.systemDaemon.plistDirectory.path()]
        )

        let services = try ServiceDiscovery(fileManager: fileManager, codec: LaunchdPlistCodec()).discoverServices()

        XCTAssertEqual(services.count, 1)
        XCTAssertEqual(services.first?.scope, .userAgent)
    }
}

private func validPlistData(label: String) -> Data {
    let plist = """
    <?xml version="1.0" encoding="UTF-8"?>
    <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
    <plist version="1.0">
    <dict>
        <key>Label</key>
        <string>\(label)</string>
        <key>ProgramArguments</key>
        <array>
            <string>/usr/bin/true</string>
        </array>
    </dict>
    </plist>
    """

    return Data(plist.utf8)
}
