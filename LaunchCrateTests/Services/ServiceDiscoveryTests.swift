import XCTest
@testable import LaunchCrate

final class ServiceDiscoveryTests: XCTestCase {
    func testDiscoverReturnsKnownScopesAndLabels() throws {
        let fileManager = FakeFileManager(
            filesByDirectory: [
                ServiceScope.userAgent.plistDirectory.path(): ["/Users/test/Library/LaunchAgents/com.example.user.plist"],
                ServiceScope.localAgent.plistDirectory.path(): ["/Library/LaunchAgents/com.example.shared.plist"],
                ServiceScope.systemDaemon.plistDirectory.path(): ["/Library/LaunchDaemons/com.example.daemon.plist"]
            ],
            dataByFile: [
                "/Users/test/Library/LaunchAgents/com.example.user.plist": validPlistData(label: "com.example.user"),
                "/Library/LaunchAgents/com.example.shared.plist": validPlistData(label: "com.example.shared"),
                "/Library/LaunchDaemons/com.example.daemon.plist": validPlistData(label: "com.example.daemon")
            ]
        )

        let services = try ServiceDiscovery(fileManager: fileManager, codec: LaunchdPlistCodec()).discoverServices()

        XCTAssertEqual(services.map(\.scope), [.userAgent, .localAgent, .systemDaemon])
        XCTAssertEqual(services.map(\.label), ["com.example.user", "com.example.shared", "com.example.daemon"])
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
