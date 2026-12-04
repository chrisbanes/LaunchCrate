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

    func testFixturesRoundTripExactly() throws {
        let names = [
            "valid-user-agent", "unknown-keys-agent", "keepalive-dict-agent", "absent-defaults-agent",
            "empty-collections-agent", "mistyped-known-keys-agent", "real-values-agent"
        ]
        let codec = LaunchdPlistCodec()
        for name in names {
            let data = try fixtureData(named: name)
            let original = try PropertyListSerialization.propertyList(from: data, format: nil)
            let roundTripped = try PropertyListSerialization.propertyList(
                from: try codec.encode(try codec.decode(data)), format: nil
            )
            XCTAssertEqual(propertyListDifferences(original, roundTripped), [], name)
        }
    }

    func testMistypedKnownKeysArePreservedAsUnmapped() throws {
        let document = try LaunchdPlistCodec().decode(try fixtureData(named: "mistyped-known-keys-agent"))

        XCTAssertNil(document.startInterval)
        XCTAssertFalse(document.runAtLoad)
        XCTAssertTrue(document.environmentVariables.isEmpty)
        XCTAssertEqual(Set(document.unmappedValues.keys), ["EnvironmentVariables", "StartInterval", "RunAtLoad"])
    }

    func testEditedGuidedFieldIsWritten() throws {
        let codec = LaunchdPlistCodec()
        var document = try codec.decode(try fixtureData(named: "absent-defaults-agent"))
        document.runAtLoad = true
        document.environmentVariables = ["K": "V"]

        let root = try parsedRoot(try codec.encode(document))

        XCTAssertEqual(propertyListDifferences(
            ["Label": "com.example.absentdefaults", "ProgramArguments": ["/usr/bin/true"],
             "RunAtLoad": true, "EnvironmentVariables": ["K": "V"]] as [String: Any],
            root
        ), [])
    }

    func testEditedMistypedKnownKeyIsWritten() throws {
        let codec = LaunchdPlistCodec()
        var document = try codec.decode(try fixtureData(named: "mistyped-known-keys-agent"))
        document.runAtLoad = true

        let root = try parsedRoot(try codec.encode(document))

        XCTAssertEqual(propertyListDifferences(true, root["RunAtLoad"] as Any), [])
        XCTAssertEqual(root["StartInterval"] as? String, "60")
    }

    func testReassigningEveryFieldKeepsSourceExactly() throws {
        let codec = LaunchdPlistCodec()
        for name in ["valid-user-agent", "absent-defaults-agent", "empty-collections-agent", "mistyped-known-keys-agent"] {
            let data = try fixtureData(named: name)
            let d = try codec.decode(data)
            // Mirrors ServiceEditorViewModel.builtDocument, which rebuilds every guided field on save.
            let rebuilt = LaunchdPlistDocument(
                label: d.label, program: d.program, programArguments: d.programArguments, runAtLoad: d.runAtLoad,
                keepAlive: d.keepAlive, workingDirectory: d.workingDirectory, environmentVariables: d.environmentVariables,
                standardOutPath: d.standardOutPath, standardErrorPath: d.standardErrorPath,
                startInterval: d.startInterval, unmappedValues: d.unmappedValues, sourceProperties: d.sourceProperties
            )
            let original = try PropertyListSerialization.propertyList(from: data, format: nil)
            let roundTripped = try PropertyListSerialization.propertyList(from: try codec.encode(rebuilt), format: nil)
            XCTAssertEqual(propertyListDifferences(original, roundTripped), [], name)
        }
    }

    func testClearedOptionalIsRemoved() throws {
        let plist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
            <key>Label</key>
            <string>com.example.cleared</string>
            <key>StandardOutPath</key>
            <string>/tmp/out.log</string>
        </dict>
        </plist>
        """
        let codec = LaunchdPlistCodec()
        var document = try codec.decode(Data(plist.utf8))
        document.standardOutPath = nil

        XCTAssertNil(try parsedRoot(try codec.encode(document))["StandardOutPath"])
    }

    func testEditedUnmappedValueIsWritten() throws {
        let codec = LaunchdPlistCodec()
        var document = try codec.decode(try fixtureData(named: "keepalive-dict-agent"))
        document.unmappedValues["CustomKey"] = "changed"

        let root = try parsedRoot(try codec.encode(document))

        XCTAssertEqual(root["CustomKey"] as? String, "changed")
        XCTAssertNotNil(root["KeepAlive"] as? [String: Any])
    }

    func testRemovedUnmappedValueIsDropped() throws {
        let codec = LaunchdPlistCodec()
        var document = try codec.decode(try fixtureData(named: "keepalive-dict-agent"))
        document.unmappedValues["CustomKey"] = nil

        XCTAssertNil(try parsedRoot(try codec.encode(document))["CustomKey"])
    }

    func testNewDocumentEncodingUnchanged() throws {
        let document = LaunchdPlistDocument(
            label: "com.example.new", program: nil, programArguments: [],
            runAtLoad: false, keepAlive: false, workingDirectory: nil, environmentVariables: [:],
            standardOutPath: nil, standardErrorPath: nil, startInterval: nil, unmappedValues: [:]
        )

        let root = try parsedRoot(try LaunchdPlistCodec().encode(document))

        XCTAssertEqual(propertyListDifferences(
            ["Label": "com.example.new", "RunAtLoad": false, "KeepAlive": false] as [String: Any], root
        ), [])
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

    func testDecodeMapsScheduleFields() throws {
        let document = try LaunchdPlistCodec().decode(try fixtureData(named: "schedule-fields-agent"))

        XCTAssertEqual(document.workingDirectory, "/tmp/work")
        XCTAssertEqual(document.environmentVariables, ["PATH": "/usr/bin", "MODE": "test"])
        XCTAssertEqual(document.startInterval, 300)
        XCTAssertEqual(document.startCalendarInterval, .init(minute: 15, hour: 3, weekday: nil, day: nil, month: nil))
        XCTAssertNil(document.unmappedValues["StartCalendarInterval"])
    }

    func testScheduleFieldsRoundTripExactly() throws {
        let codec = LaunchdPlistCodec()
        for name in ["schedule-fields-agent", "calendar-array-agent"] {
            let data = try fixtureData(named: name)
            let original = try PropertyListSerialization.propertyList(from: data, format: nil)
            let roundTripped = try PropertyListSerialization.propertyList(
                from: try codec.encode(try codec.decode(data)), format: nil
            )
            XCTAssertEqual(propertyListDifferences(original, roundTripped), [], name)
        }

        // An empty calendar means "every minute"; it must stay `{}`, not vanish.
        let empty = Data("""
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0"><dict>
        <key>Label</key><string>com.example.everyminute</string>
        <key>StartCalendarInterval</key><dict/>
        </dict></plist>
        """.utf8)
        var document = try codec.decode(empty)
        XCTAssertEqual(document.startCalendarInterval, .init(minute: nil, hour: nil, weekday: nil, day: nil, month: nil))
        XCTAssertEqual(propertyListDifferences(
            try PropertyListSerialization.propertyList(from: empty, format: nil),
            try PropertyListSerialization.propertyList(from: try codec.encode(document), format: nil)
        ), [])
        document.startCalendarInterval = nil
        XCTAssertNil(try parsedRoot(try codec.encode(document))["StartCalendarInterval"])
    }

    func testEditedScheduleFieldsAreWritten() throws {
        let codec = LaunchdPlistCodec()
        var document = try codec.decode(try fixtureData(named: "schedule-fields-agent"))
        document.workingDirectory = "/var/tmp"
        document.environmentVariables = ["A": "1"]
        document.startInterval = 60
        document.startCalendarInterval = .init(minute: 0, hour: nil, weekday: 1, day: nil, month: nil)

        var root = try parsedRoot(try codec.encode(document))

        XCTAssertEqual(root["WorkingDirectory"] as? String, "/var/tmp")
        XCTAssertEqual(root["EnvironmentVariables"] as? [String: String], ["A": "1"])
        XCTAssertEqual(propertyListDifferences(60, root["StartInterval"] as Any), [])
        XCTAssertEqual(propertyListDifferences(
            ["Minute": 0, "Weekday": 1] as [String: Any], root["StartCalendarInterval"] as Any
        ), [])

        document.startCalendarInterval = nil
        document.workingDirectory = nil
        root = try parsedRoot(try codec.encode(document))

        XCTAssertNil(root["StartCalendarInterval"])
        XCTAssertNil(root["WorkingDirectory"])
    }

    func testCalendarArrayAndInvalidFormsAreUnmapped() throws {
        let codec = LaunchdPlistCodec()
        let array = try codec.decode(try fixtureData(named: "calendar-array-agent"))
        XCTAssertNil(array.startCalendarInterval)
        XCTAssertNotNil(array.unmappedValues["StartCalendarInterval"])

        for calendar in [
            "<key>Hour</key><real>3</real>",
            "<key>Hour</key><integer>3</integer><key>Second</key><integer>1</integer>",
            "<key>Hour</key><true/>"
        ] {
            let plist = """
            <?xml version="1.0" encoding="UTF-8"?>
            <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
            <plist version="1.0"><dict>
            <key>Label</key><string>com.example.calendar</string>
            <key>StartCalendarInterval</key><dict>\(calendar)</dict>
            </dict></plist>
            """
            let document = try codec.decode(Data(plist.utf8))
            XCTAssertNil(document.startCalendarInterval, calendar)
            XCTAssertNotNil(document.unmappedValues["StartCalendarInterval"], calendar)
        }
    }

    func testNewDocumentWritesCalendarOnlyWhenSet() throws {
        var document = LaunchdPlistDocument(
            label: "com.example.new", program: nil, programArguments: [],
            runAtLoad: false, keepAlive: false, workingDirectory: nil, environmentVariables: [:],
            standardOutPath: nil, standardErrorPath: nil, startInterval: nil,
            startCalendarInterval: .init(minute: 5, hour: nil, weekday: nil, day: nil, month: nil),
            unmappedValues: [:]
        )

        XCTAssertEqual(propertyListDifferences(
            ["Minute": 5] as [String: Any],
            try parsedRoot(try LaunchdPlistCodec().encode(document))["StartCalendarInterval"] as Any
        ), [])

        document.startCalendarInterval = nil
        XCTAssertNil(try parsedRoot(try LaunchdPlistCodec().encode(document))["StartCalendarInterval"])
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

private func parsedRoot(_ data: Data) throws -> [String: Any] {
    try XCTUnwrap(try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
}

private final class FixtureBundleToken {}
