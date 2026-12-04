import XCTest
@testable import LaunchCrate

final class LaunchdPlistCodecTests: XCTestCase {
    func testDecodeMapsGuidedFields() throws {
        let data = try fixtureData(named: "valid-user-agent")

        let document = try LaunchdPlistCodec().decode(data)

        XCTAssertEqual(document.label, "com.example.backup")
        XCTAssertEqual(document.programArguments, ["/usr/bin/true"])
        XCTAssertTrue(document.runAtLoad)
    }

    func testEncodePreservesUnknownKeys() throws {
        let data = try fixtureData(named: "unknown-keys-agent")
        let codec = LaunchdPlistCodec()
        var document = try codec.decode(data)
        document.standardOutPath = "/tmp/sync.log"

        let encoded = try codec.encode(document)
        let root = try XCTUnwrap(
            try PropertyListSerialization.propertyList(from: encoded, format: nil) as? [String: Any]
        )

        XCTAssertEqual(root["ProcessType"] as? String, "Background")
        XCTAssertEqual(root["StandardOutPath"] as? String, "/tmp/sync.log")
    }

    func testDecodeKeepAliveDictMovesToUnmappedValues() throws {
        let data = try fixtureData(named: "keepalive-dict-agent")

        let document = try LaunchdPlistCodec().decode(data)

        XCTAssertFalse(document.keepAlive)
        let keepAliveValue = try XCTUnwrap(document.unmappedValues["KeepAlive"])
        let keepAliveDict = try XCTUnwrap(keepAliveValue.base as? [String: Any])
        XCTAssertEqual(keepAliveDict["NetworkState"] as? Bool, true)
        XCTAssertEqual(document.unmappedValues["CustomKey"]?.base as? String, "custom-value")
    }

    func testEncodeKeepAliveDictRoundTrips() throws {
        let data = try fixtureData(named: "keepalive-dict-agent")
        let codec = LaunchdPlistCodec()

        let document = try codec.decode(data)
        let encoded = try codec.encode(document)
        let root = try XCTUnwrap(
            try PropertyListSerialization.propertyList(from: encoded, format: nil) as? [String: Any]
        )

        let keepAliveDict = try XCTUnwrap(root["KeepAlive"] as? [String: Any])
        XCTAssertEqual(keepAliveDict["NetworkState"] as? Bool, true)
    }

    func testFullRoundTripPreservesAllFields() throws {
        let data = try fixtureData(named: "keepalive-dict-agent")
        let codec = LaunchdPlistCodec()

        let original = try codec.decode(data)
        let encoded = try codec.encode(original)
        let roundTripped = try codec.decode(encoded)

        XCTAssertEqual(original.label, roundTripped.label)
        XCTAssertEqual(original.program, roundTripped.program)
        XCTAssertEqual(original.programArguments, roundTripped.programArguments)
        XCTAssertEqual(original.runAtLoad, roundTripped.runAtLoad)
        XCTAssertEqual(original.keepAlive, roundTripped.keepAlive)
        XCTAssertEqual(original.workingDirectory, roundTripped.workingDirectory)
        XCTAssertEqual(original.environmentVariables, roundTripped.environmentVariables)
        XCTAssertEqual(original.standardOutPath, roundTripped.standardOutPath)
        XCTAssertEqual(original.standardErrorPath, roundTripped.standardErrorPath)
        XCTAssertEqual(original.startInterval, roundTripped.startInterval)
        XCTAssertEqual(original.unmappedValues.count, roundTripped.unmappedValues.count)
        XCTAssertEqual(original.unmappedValues["KeepAlive"], roundTripped.unmappedValues["KeepAlive"])
        XCTAssertEqual(original.unmappedValues["CustomKey"], roundTripped.unmappedValues["CustomKey"])
    }

    func testDecodeKeepAliveBoolWorks() throws {
        let plist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
            <key>Label</key>
            <string>com.example.boolkeepalive</string>
            <key>KeepAlive</key>
            <true/>
        </dict>
        </plist>
        """

        let document = try LaunchdPlistCodec().decode(Data(plist.utf8))

        XCTAssertTrue(document.keepAlive)
        XCTAssertNil(document.unmappedValues["KeepAlive"])
    }

    func testDecodeMissingLabelThrows() {
        let plist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
            <key>ProgramArguments</key>
            <array><string>/usr/bin/true</string></array>
        </dict>
        </plist>
        """

        XCTAssertThrowsError(try LaunchdPlistCodec().decode(Data(plist.utf8)))
    }

    func testDecodeEmptyLabelThrows() {
        let plist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
            <key>Label</key>
            <string>   </string>
        </dict>
        </plist>
        """

        XCTAssertThrowsError(try LaunchdPlistCodec().decode(Data(plist.utf8)))
    }

    func testDecodeNonDictRootThrows() {
        let plist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <array><string>not a dict</string></array>
        </plist>
        """

        XCTAssertThrowsError(try LaunchdPlistCodec().decode(Data(plist.utf8)))
    }
}

final class ServiceScopeTests: XCTestCase {
    func testUserAgentPlistDirectory() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let expected = home.appending(path: "Library/LaunchAgents")
        XCTAssertEqual(ServiceScope.userAgent.plistDirectory, expected)
    }

    func testLocalAgentPlistDirectory() {
        XCTAssertEqual(ServiceScope.localAgent.plistDirectory.path, "/Library/LaunchAgents")
    }

    func testSystemDaemonPlistDirectory() {
        XCTAssertEqual(ServiceScope.systemDaemon.plistDirectory.path, "/Library/LaunchDaemons")
    }
}

private func fixtureData(named name: String) throws -> Data {
    let url = try XCTUnwrap(Bundle(for: FixtureBundleToken.self).url(forResource: name, withExtension: "plist"))
    return try Data(contentsOf: url)
}

private final class FixtureBundleToken {}
