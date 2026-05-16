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
}

private func fixtureData(named name: String) throws -> Data {
    let url = try XCTUnwrap(Bundle(for: FixtureBundleToken.self).url(forResource: name, withExtension: "plist"))
    return try Data(contentsOf: url)
}

private final class FixtureBundleToken {}
