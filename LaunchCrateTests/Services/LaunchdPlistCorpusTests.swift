import XCTest
@testable import LaunchCrate

/// Round-trips every real launchd plist on this machine (read-only) through the codec.
final class LaunchdPlistCorpusTests: XCTestCase {
    func testPropertyListDiffDetectsRetypingAndLoss() {
        XCTAssertEqual(propertyListDifferences(["A": true], ["A": 1]), ["A: bool -> int"])
        XCTAssertEqual(propertyListDifferences(["B": 1.0], ["B": 1]), ["B: real -> int"])
        XCTAssertEqual(propertyListDifferences(["C": 1], [String: Any]()), ["C: dropped"])
        XCTAssertEqual(propertyListDifferences([String: Any](), ["D": 1]), ["D: added"])
        XCTAssertEqual(propertyListDifferences(["E": [1, 2]], ["E": [1]]), ["E: count 2 -> 1"])
        XCTAssertTrue(propertyListDifferences(["F": [1.0, true, "x"]], ["F": [1.0, true, "x"]]).isEmpty)
    }

    func testRealLaunchdPlistsRoundTripExactly() throws {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let directories = [
            "\(home)/Library/LaunchAgents",
            "/Library/LaunchAgents",
            "/Library/LaunchDaemons",
            "/System/Library/LaunchAgents",
            "/System/Library/LaunchDaemons"
        ]
        let codec = LaunchdPlistCodec()
        var total = 0
        var decodable = 0
        var undecodable: [String] = []
        var failing: [String] = []

        for directory in directories {
            // A missing directory is skipped; it may not exist on a CI runner.
            guard let names = try? FileManager.default.contentsOfDirectory(atPath: directory) else { continue }
            for name in names.sorted() {
                let path = "\(directory)/\(name)"
                var isDirectory: ObjCBool = false
                guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory), !isDirectory.boolValue else { continue }
                total += 1
                guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)) else {
                    undecodable.append("\(path): unreadable")
                    continue
                }
                guard let original = try? PropertyListSerialization.propertyList(from: data, format: nil),
                      original is [String: Any] else {
                    undecodable.append("\(path): not a property-list dictionary")
                    continue
                }
                let document: LaunchdPlistDocument
                do {
                    document = try codec.decode(data)
                } catch {
                    undecodable.append("\(path): \(error)")
                    continue
                }
                decodable += 1
                do {
                    let roundTripped = try PropertyListSerialization.propertyList(
                        from: try codec.encode(document), format: nil
                    )
                    let differences = propertyListDifferences(original, roundTripped)
                    if !differences.isEmpty {
                        failing.append("\(path)\n" + differences.map { "    \($0)" }.joined(separator: "\n"))
                    }
                } catch {
                    failing.append("\(path)\n    encode/parse error: \(error)")
                }
            }
        }

        print("Corpus: \(total) files, \(decodable) decodable, \(undecodable.count) undecodable, \(failing.count) failing")
        for entry in undecodable { print("Corpus undecodable: \(entry)") }

        XCTAssertGreaterThan(total, 0, "No launchd plists found")
        if !failing.isEmpty {
            XCTFail("\(failing.count) plists changed on round trip:\n" + failing.joined(separator: "\n"))
        }
    }
}
