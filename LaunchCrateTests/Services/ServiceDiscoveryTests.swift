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

    func testDiscoverListsMalformedPlistWithLintError() throws {
        let userDir = ServiceScope.userAgent.plistDirectory.path()
        let malformedPath = "\(userDir)/com.example.malformed.plist"
        let fileManager = FakeFileManager(
            filesByDirectory: [userDir: ["com.example.good.plist", "com.example.malformed.plist"]],
            dataByFile: [
                "\(userDir)/com.example.good.plist": validPlistData(label: "com.example.good"),
                malformedPath: try malformedFixtureData()
            ]
        )
        let lint = StubProcessRunner(output: ProcessOutput(status: 1, stdout: "", stderr: "\(malformedPath): (Close tag on line 10 does not match open tag array)\n"))

        let services = try ServiceDiscovery(fileManager: fileManager, codec: LaunchdPlistCodec(), processRunner: lint).discoverServices()

        XCTAssertEqual(services.map(\.label), ["com.example.good", "com.example.malformed.plist"])
        XCTAssertNil(services[0].lintError)
        XCTAssertEqual(services[1].lintError, "(Close tag on line 10 does not match open tag array)")
        XCTAssertEqual(services[1].plistPath, malformedPath)
        XCTAssertEqual(lint.calls.map(\.executable), ["/usr/bin/plutil"])
        XCTAssertEqual(lint.calls.map(\.arguments), [["-lint", malformedPath]])
    }

    func testDiscoverListsUndecodablePlistWithCodecError() throws {
        let userDir = ServiceScope.userAgent.plistDirectory.path()
        let fileManager = FakeFileManager(
            filesByDirectory: [userDir: ["bad.plist", "com.example.good.plist"]],
            dataByFile: [
                "\(userDir)/bad.plist": validPlistData(label: ""),
                "\(userDir)/com.example.good.plist": validPlistData(label: "com.example.good")
            ]
        )
        let lint = StubProcessRunner(output: ProcessOutput(status: 0, stdout: "\(userDir)/bad.plist: OK\n", stderr: ""))

        let services = try ServiceDiscovery(fileManager: fileManager, codec: LaunchdPlistCodec(), processRunner: lint).discoverServices()

        XCTAssertEqual(services.map(\.label), ["bad.plist", "com.example.good"])
        XCTAssertEqual(services[0].lintError, "Missing or empty Label key")
        XCTAssertNotEqual(services[0].id, services[1].id)
    }

    func testDiscoverListsUnreadablePlist() throws {
        let userDir = ServiceScope.userAgent.plistDirectory.path()
        let fileManager = FakeFileManager(filesByDirectory: [userDir: ["gone.plist"]], dataByFile: [:])
        let lint = StubProcessRunner(output: ProcessOutput(status: 0, stdout: "", stderr: ""))

        let services = try ServiceDiscovery(fileManager: fileManager, codec: LaunchdPlistCodec(), processRunner: lint).discoverServices()

        XCTAssertEqual(services.map(\.label), ["gone.plist"])
        XCTAssertEqual(services.first?.lintError, "Couldn't read \(userDir)/gone.plist.")
    }

    func testDiscoverUsesUnencodedPathForFileNamesWithSpaces() throws {
        let userDir = ServiceScope.userAgent.plistDirectory.path(percentEncoded: false)
        let path = "\(userDir)/My Agent é.plist"
        let fileManager = FakeFileManager(filesByDirectory: [userDir: ["My Agent é.plist"]], dataByFile: [path: validPlistData(label: "com.example.spaced")])

        let services = try ServiceDiscovery(fileManager: fileManager, codec: LaunchdPlistCodec(), processRunner: StubProcessRunner(output: ProcessOutput(status: 0, stdout: "", stderr: ""))).discoverServices()

        XCTAssertEqual(services.map(\.label), ["com.example.spaced"])
        XCTAssertEqual(services.first?.plistPath, path)
        XCTAssertNil(services.first?.lintError)
    }

    func testLintMessageIsNilWhenPlutilFailsSilently() {
        let lint = StubProcessRunner(output: ProcessOutput(status: 1, stdout: "", stderr: "\n"))

        XCTAssertNil(ServiceDiscovery(fileManager: FakeFileManager(filesByDirectory: [:], dataByFile: [:]), codec: LaunchdPlistCodec(), processRunner: lint).lintMessage(forPlistAt: "/tmp/x.plist"))
    }

    func testLintMessageStripsOnlyTheExactPathPrefix() {
        let path = "/tmp/odd: name.plist"
        let lint = StubProcessRunner(output: ProcessOutput(status: 1, stdout: "", stderr: "\(path): Unexpected character: at line 1\n"))

        let message = ServiceDiscovery(fileManager: FakeFileManager(filesByDirectory: [:], dataByFile: [:]), codec: LaunchdPlistCodec(), processRunner: lint)
            .lintMessage(forPlistAt: path)

        XCTAssertEqual(message, "Unexpected character: at line 1")
    }

    func testPlutilLintReportsMalformedFixture() throws {
        // The only real-process test here: headless, read-only plutil on a bundled fixture.
        let url = try XCTUnwrap(Bundle(for: StubProcessRunner.self).url(forResource: "malformed-agent-plist", withExtension: "txt"))

        let message = try XCTUnwrap(ServiceDiscovery(fileManager: FileManager.default, codec: LaunchdPlistCodec(), processRunner: ProcessRunner()).lintMessage(forPlistAt: url.path))

        XCTAssertTrue(message.contains("does not match open tag array"), message)
        XCTAssertFalse(message.hasPrefix("/"), message)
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

/// Records each process call and returns one configured output.
final class StubProcessRunner: ProcessRunning {
    let output: ProcessOutput
    private(set) var calls: [(executable: String, arguments: [String])] = []

    init(output: ProcessOutput) { self.output = output }

    func run(_ executable: String, arguments: [String]) throws -> ProcessOutput {
        calls.append((executable, arguments))
        return output
    }
}

func malformedFixtureData() throws -> Data {
    let url = try XCTUnwrap(Bundle(for: StubProcessRunner.self).url(forResource: "malformed-agent-plist", withExtension: "txt"))
    return try Data(contentsOf: url)
}
