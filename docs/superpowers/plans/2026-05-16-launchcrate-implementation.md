# LaunchCrate V1 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a Mac-native SwiftUI app that discovers `launchd` services, shows their state, allows user-scope control and editing, and explains failures without dropping users into Terminal.

**Architecture:** Use an XcodeGen-managed macOS app target with isolated Foundation services for plist parsing, service discovery, `launchctl` execution, diagnostics, and preferences persistence. Keep SwiftUI views thin by driving them from view models and a small repository layer so the app logic remains unit-testable without privileged system setup.

**Tech Stack:** SwiftUI, Foundation, XCTest, XcodeGen, UserDefaults, `launchctl`

---

## Planned File Structure

### Project Files

- `project.yml` — XcodeGen project definition for the macOS app and unit-test target.
- `LaunchCrate.xcodeproj/` — generated build artifact; do not hand-edit.

### App Shell

- `LaunchCrate/App/LaunchCrateApp.swift` — SwiftUI app entry point.
- `LaunchCrate/App/AppModel.swift` — top-level observable app state and dependency wiring.

### Models

- `LaunchCrate/Models/ServiceScope.swift` — user agent, local agent, system daemon scope definitions.
- `LaunchCrate/Models/LaunchdPlistDocument.swift` — editable plist model preserving unknown keys.
- `LaunchCrate/Models/LaunchService.swift` — merged service record shown by the UI.
- `LaunchCrate/Models/ServiceRuntimeState.swift` — mapped `launchctl` state and action availability.
- `LaunchCrate/Models/ServiceDiagnostics.swift` — friendly summary, warnings, and raw details.
- `LaunchCrate/Models/AppPreferences.swift` — persisted UI preferences.

### Services

- `LaunchCrate/Services/LaunchdPlistCodec.swift` — plist decode/encode with unknown-key preservation.
- `LaunchCrate/Services/ServiceDiscovery.swift` — file-system enumeration for supported scopes.
- `LaunchCrate/Services/ProcessRunner.swift` — shell execution abstraction.
- `LaunchCrate/Services/LaunchctlClient.swift` — read/control wrapper around `launchctl`.
- `LaunchCrate/Services/PrivilegePolicy.swift` — availability rules for reads, edits, and control actions.
- `LaunchCrate/Services/DiagnosticsEngine.swift` — derived health and likely-cause generation.
- `LaunchCrate/Services/PreferencesStore.swift` — `UserDefaults` persistence.
- `LaunchCrate/Services/LaunchdRepository.swift` — orchestration layer joining discovery, state, diagnostics, and save/control operations.

### View Models

- `LaunchCrate/ViewModels/ServicesListViewModel.swift` — filtering, sorting, selection, refresh state.
- `LaunchCrate/ViewModels/ServiceInspectorViewModel.swift` — selected-service actions, warning banners, diagnostics tabs.
- `LaunchCrate/ViewModels/ServiceEditorViewModel.swift` — guided edit/create form, validation, raw plist preview.
- `LaunchCrate/ViewModels/PreferencesViewModel.swift` — app preferences editing.

### Views

- `LaunchCrate/Views/ServicesWindowView.swift` — root split view.
- `LaunchCrate/Views/SidebarView.swift` — service-scope and special-filter navigation.
- `LaunchCrate/Views/ServicesTableView.swift` — main services list/table.
- `LaunchCrate/Views/ServiceInspectorView.swift` — selected-service summary and tabs.
- `LaunchCrate/Views/DiagnosticsPanelView.swift` — friendly diagnosis plus raw details.
- `LaunchCrate/Views/ServiceEditorView.swift` — guided edit form and raw plist preview.
- `LaunchCrate/Views/CreateServiceView.swift` — user LaunchAgent creation flow.
- `LaunchCrate/Views/PreferencesView.swift` — app-level settings.

### Support and Fixtures

- `LaunchCrate/Support/PreviewFixtures.swift` — static preview data for SwiftUI previews.
- `LaunchCrateTests/Fixtures/Plists/valid-user-agent.plist` — baseline parse fixture.
- `LaunchCrateTests/Fixtures/Plists/unknown-keys-agent.plist` — round-trip preservation fixture.
- `LaunchCrateTests/Fixtures/Launchctl/print-running.txt` — running-state output fixture.
- `LaunchCrateTests/Fixtures/Launchctl/print-failed.txt` — failed-state output fixture.

### Tests

- `LaunchCrateTests/App/AppModelTests.swift` — app state smoke tests.
- `LaunchCrateTests/Services/LaunchdPlistCodecTests.swift` — plist round-trip and validation tests.
- `LaunchCrateTests/Services/ServiceDiscoveryTests.swift` — scope enumeration tests.
- `LaunchCrateTests/Services/LaunchctlClientTests.swift` — command mapping and state parsing tests.
- `LaunchCrateTests/Services/DiagnosticsEngineTests.swift` — health and likely-cause derivation tests.
- `LaunchCrateTests/Services/LaunchdRepositoryTests.swift` — orchestration tests.
- `LaunchCrateTests/ViewModels/ServicesListViewModelTests.swift` — filtering, sorting, selection tests.
- `LaunchCrateTests/ViewModels/ServiceEditorViewModelTests.swift` — validation, warnings, save gating tests.
- `LaunchCrateTests/ViewModels/PreferencesViewModelTests.swift` — preferences persistence tests.

### Task 1: Scaffold The App Shell

**Files:**
- Create: `project.yml`
- Create: `LaunchCrate/App/LaunchCrateApp.swift`
- Create: `LaunchCrate/App/AppModel.swift`
- Create: `LaunchCrate/Models/AppPreferences.swift`
- Create: `LaunchCrate/Views/ServicesWindowView.swift`
- Create: `LaunchCrateTests/App/AppModelTests.swift`

- [ ] **Step 1: Write the failing test and project skeleton**

```yaml
# project.yml
name: LaunchCrate
options:
  minimumXcodeGenVersion: 2.38.0
targets:
  LaunchCrate:
    type: application
    platform: macOS
    deploymentTarget: "14.0"
    sources:
      - LaunchCrate
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: dev.launchcrate.app
        SWIFT_VERSION: 5.10
        GENERATE_INFOPLIST_FILE: YES
  LaunchCrateTests:
    type: bundle.unit-test
    platform: macOS
    sources:
      - LaunchCrateTests
    resources:
      - LaunchCrateTests/Fixtures
    dependencies:
      - target: LaunchCrate
    settings:
      base:
        BUNDLE_LOADER: "$(TEST_HOST)"
schemes:
  LaunchCrate:
    build:
      targets:
        LaunchCrate: all
    test:
      targets:
        - LaunchCrateTests
```

```swift
// LaunchCrateTests/App/AppModelTests.swift
import XCTest
@testable import LaunchCrate

final class AppModelTests: XCTestCase {
    func testDefaultsSelectAllServicesAndHideAdvancedFields() {
        let model = AppModel()

        XCTAssertEqual(model.sidebarSelection, .allServices)
        XCTAssertFalse(model.preferences.showAdvancedFields)
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `xcodegen generate && xcodebuild test -scheme LaunchCrate -destination 'platform=macOS' -only-testing:LaunchCrateTests/AppModelTests`
Expected: FAIL with a compile error like `cannot find 'AppModel' in scope`.

- [ ] **Step 3: Write minimal implementation**

```swift
// LaunchCrate/Models/AppPreferences.swift
import Foundation

struct AppPreferences: Equatable {
    var showAdvancedFields = false
}
```

```swift
// LaunchCrate/App/AppModel.swift
import Foundation
import Observation

@Observable
final class AppModel {
    enum SidebarSelection: Hashable {
        case allServices
        case userAgents
        case localAgents
        case systemDaemons
        case failed
        case preferences
    }

    var sidebarSelection: SidebarSelection = .allServices
    var preferences = AppPreferences()
}
```

```swift
// LaunchCrate/Views/ServicesWindowView.swift
import SwiftUI

struct ServicesWindowView: View {
    @Bindable var model: AppModel

    var body: some View {
        NavigationSplitView {
            Text("LaunchCrate")
        } detail: {
            Text("Services")
        }
        .frame(minWidth: 980, minHeight: 640)
    }
}
```

```swift
// LaunchCrate/App/LaunchCrateApp.swift
import SwiftUI

@main
struct LaunchCrateApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            ServicesWindowView(model: model)
        }
    }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `xcodegen generate && xcodebuild test -scheme LaunchCrate -destination 'platform=macOS' -only-testing:LaunchCrateTests/AppModelTests`
Expected: PASS with `** TEST SUCCEEDED **`.

- [ ] **Step 5: Commit**

```bash
git add project.yml LaunchCrate LaunchCrateTests
git commit -m "feat: scaffold LaunchCrate app shell"
```

### Task 2: Implement Plist Parsing And Round-Tripping

**Files:**
- Create: `LaunchCrate/Models/ServiceScope.swift`
- Create: `LaunchCrate/Models/LaunchdPlistDocument.swift`
- Create: `LaunchCrate/Services/LaunchdPlistCodec.swift`
- Create: `LaunchCrateTests/Fixtures/Plists/valid-user-agent.plist`
- Create: `LaunchCrateTests/Fixtures/Plists/unknown-keys-agent.plist`
- Create: `LaunchCrateTests/Services/LaunchdPlistCodecTests.swift`

- [ ] **Step 1: Write the failing tests and fixtures**

```xml
<!-- LaunchCrateTests/Fixtures/Plists/valid-user-agent.plist -->
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.example.backup</string>
    <key>ProgramArguments</key>
    <array>
        <string>/usr/bin/true</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
</dict>
</plist>
```

```xml
<!-- LaunchCrateTests/Fixtures/Plists/unknown-keys-agent.plist -->
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.example.sync</string>
    <key>ProgramArguments</key>
    <array>
        <string>/usr/bin/env</string>
        <string>swift</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>ProcessType</key>
    <string>Background</string>
</dict>
</plist>
```

```swift
// LaunchCrateTests/Services/LaunchdPlistCodecTests.swift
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
    let url = try XCTUnwrap(Bundle(for: FixtureBundleToken.self).url(forResource: name, withExtension: "plist", subdirectory: "Fixtures/Plists"))
    return try Data(contentsOf: url)
}

private final class FixtureBundleToken {}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `xcodegen generate && xcodebuild test -scheme LaunchCrate -destination 'platform=macOS' -only-testing:LaunchCrateTests/LaunchdPlistCodecTests`
Expected: FAIL with compile errors for `LaunchdPlistCodec` and `LaunchdPlistDocument`.

- [ ] **Step 3: Write minimal implementation**

```swift
// LaunchCrate/Models/ServiceScope.swift
import Foundation

enum ServiceScope: String, CaseIterable, Codable {
    case userAgent
    case localAgent
    case systemDaemon

    var plistDirectory: URL {
        switch self {
        case .userAgent:
            return FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library/LaunchAgents")
        case .localAgent:
            return URL(filePath: "/Library/LaunchAgents")
        case .systemDaemon:
            return URL(filePath: "/Library/LaunchDaemons")
        }
    }
}
```

```swift
// LaunchCrate/Models/LaunchdPlistDocument.swift
import Foundation

struct LaunchdPlistDocument: Equatable {
    var label: String
    var program: String?
    var programArguments: [String]
    var runAtLoad: Bool
    var keepAlive: Bool
    var workingDirectory: String?
    var environmentVariables: [String: String]
    var standardOutPath: String?
    var standardErrorPath: String?
    var startInterval: Int?
    var unmappedValues: [String: AnyEquatable]
}

struct AnyEquatable: Equatable {
    let value: AnyHashable

    init(_ value: some Hashable) {
        self.value = AnyHashable(value)
    }
}
```

```swift
// LaunchCrate/Services/LaunchdPlistCodec.swift
import Foundation

struct LaunchdPlistCodec {
    func decode(_ data: Data) throws -> LaunchdPlistDocument {
        let root = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] ?? [:]
        let knownKeys: Set<String> = [
            "Label", "Program", "ProgramArguments", "RunAtLoad", "KeepAlive", "WorkingDirectory",
            "EnvironmentVariables", "StandardOutPath", "StandardErrorPath", "StartInterval"
        ]

        let unknown = root
            .filter { !knownKeys.contains($0.key) }
            .reduce(into: [String: AnyEquatable]()) { partial, item in
                if let hashable = item.value as? AnyHashable {
                    partial[item.key] = AnyEquatable(hashable)
                }
            }

        return LaunchdPlistDocument(
            label: root["Label"] as? String ?? "",
            program: root["Program"] as? String,
            programArguments: root["ProgramArguments"] as? [String] ?? [],
            runAtLoad: root["RunAtLoad"] as? Bool ?? false,
            keepAlive: root["KeepAlive"] as? Bool ?? false,
            workingDirectory: root["WorkingDirectory"] as? String,
            environmentVariables: root["EnvironmentVariables"] as? [String: String] ?? [:],
            standardOutPath: root["StandardOutPath"] as? String,
            standardErrorPath: root["StandardErrorPath"] as? String,
            startInterval: root["StartInterval"] as? Int,
            unmappedValues: unknown
        )
    }

    func encode(_ document: LaunchdPlistDocument) throws -> Data {
        var root: [String: Any] = document.unmappedValues.mapValues(\.value.base)
        root["Label"] = document.label
        if let program = document.program { root["Program"] = program }
        if !document.programArguments.isEmpty { root["ProgramArguments"] = document.programArguments }
        root["RunAtLoad"] = document.runAtLoad
        root["KeepAlive"] = document.keepAlive
        if let workingDirectory = document.workingDirectory { root["WorkingDirectory"] = workingDirectory }
        if !document.environmentVariables.isEmpty { root["EnvironmentVariables"] = document.environmentVariables }
        if let standardOutPath = document.standardOutPath { root["StandardOutPath"] = standardOutPath }
        if let standardErrorPath = document.standardErrorPath { root["StandardErrorPath"] = standardErrorPath }
        if let startInterval = document.startInterval { root["StartInterval"] = startInterval }

        return try PropertyListSerialization.data(fromPropertyList: root, format: .xml, options: 0)
    }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `xcodegen generate && xcodebuild test -scheme LaunchCrate -destination 'platform=macOS' -only-testing:LaunchCrateTests/LaunchdPlistCodecTests`
Expected: PASS with `** TEST SUCCEEDED **`.

- [ ] **Step 5: Commit**

```bash
git add LaunchCrate/Models LaunchCrate/Services LaunchCrateTests/Fixtures LaunchCrateTests/Services project.yml
git commit -m "feat: add plist parsing and round-trip preservation"
```

### Task 3: Discover Services Across Supported Scopes

**Files:**
- Create: `LaunchCrate/Models/LaunchService.swift`
- Create: `LaunchCrate/Services/ServiceDiscovery.swift`
- Create: `LaunchCrateTests/Services/ServiceDiscoveryTests.swift`

- [ ] **Step 1: Write the failing test**

```swift
// LaunchCrateTests/Services/ServiceDiscoveryTests.swift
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
    <?xml version=\"1.0\" encoding=\"UTF-8\"?>
    <!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">
    <plist version=\"1.0\">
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
```

- [ ] **Step 2: Run test to verify it fails**

Run: `xcodegen generate && xcodebuild test -scheme LaunchCrate -destination 'platform=macOS' -only-testing:LaunchCrateTests/ServiceDiscoveryTests`
Expected: FAIL with compile errors for `ServiceDiscovery`, `LaunchService`, and `FakeFileManager`.

- [ ] **Step 3: Write minimal implementation**

```swift
// LaunchCrate/Models/LaunchService.swift
import Foundation

struct LaunchService: Identifiable, Equatable {
    let id: String
    let label: String
    let scope: ServiceScope
    let plistPath: String
    let document: LaunchdPlistDocument

    init(label: String, scope: ServiceScope, plistPath: String, document: LaunchdPlistDocument) {
        self.id = "\(scope.rawValue):\(label)"
        self.label = label
        self.scope = scope
        self.plistPath = plistPath
        self.document = document
    }
}
```

```swift
// LaunchCrate/Services/ServiceDiscovery.swift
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
        try ServiceScope.allCases.flatMap { scope in
            let directory = scope.plistDirectory.path()
            let files = try (fileManager.contentsOfDirectory(atPath: directory)).filter { $0.hasSuffix(".plist") }.sorted()

            return try files.compactMap { name in
                let fullPath = URL(filePath: directory).appending(path: name).path()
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
        filesByDirectory[path, default: []].map { URL(filePath: $0).lastPathComponent }
    }

    func contents(atPath path: String) -> Data? {
        dataByFile[path]
    }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `xcodegen generate && xcodebuild test -scheme LaunchCrate -destination 'platform=macOS' -only-testing:LaunchCrateTests/ServiceDiscoveryTests`
Expected: PASS with `** TEST SUCCEEDED **`.

- [ ] **Step 5: Commit**

```bash
git add LaunchCrate/Models/LaunchService.swift LaunchCrate/Services/ServiceDiscovery.swift LaunchCrateTests/Services/ServiceDiscoveryTests.swift
git commit -m "feat: discover launchd services across supported scopes"
```

### Task 4: Add Launchctl Integration And Privilege Gating

**Files:**
- Create: `LaunchCrate/Models/ServiceRuntimeState.swift`
- Create: `LaunchCrate/Services/ProcessRunner.swift`
- Create: `LaunchCrate/Services/LaunchctlClient.swift`
- Create: `LaunchCrate/Services/PrivilegePolicy.swift`
- Create: `LaunchCrateTests/Fixtures/Launchctl/print-running.txt`
- Create: `LaunchCrateTests/Fixtures/Launchctl/print-failed.txt`
- Create: `LaunchCrateTests/Services/LaunchctlClientTests.swift`

- [ ] **Step 1: Write the failing tests**

```swift
// LaunchCrateTests/Services/LaunchctlClientTests.swift
import XCTest
@testable import LaunchCrate

final class LaunchctlClientTests: XCTestCase {
    func testStatusMapsRunningOutput() throws {
        let runner = StubProcessRunner(outputs: [
            ["/bin/launchctl", "print", "gui/501/com.example.user"]: ProcessOutput(
                status: 0,
                stdout: "state = running\nlast exit code = 0\n",
                stderr: ""
            )
        ])

        let state = try LaunchctlClient(processRunner: runner).status(for: "com.example.user", scope: .userAgent)

        XCTAssertEqual(state.health, .healthy)
        XCTAssertTrue(state.isLoaded)
        XCTAssertEqual(state.lastExitCode, 0)
    }

    func testPrivilegePolicyBlocksMutatingSystemScopes() {
        let policy = PrivilegePolicy()

        XCTAssertTrue(policy.canEdit(scope: .userAgent))
        XCTAssertFalse(policy.canEdit(scope: .localAgent))
        XCTAssertFalse(policy.canControl(scope: .systemDaemon))
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `xcodegen generate && xcodebuild test -scheme LaunchCrate -destination 'platform=macOS' -only-testing:LaunchCrateTests/LaunchctlClientTests`
Expected: FAIL with compile errors for `LaunchctlClient`, `ServiceRuntimeState`, and `PrivilegePolicy`.

- [ ] **Step 3: Write minimal implementation**

```swift
// LaunchCrate/Models/ServiceRuntimeState.swift
import Foundation

struct ServiceRuntimeState: Equatable {
    enum Health: Equatable {
        case healthy
        case warning
        case failed
        case unknown
    }

    var isLoaded: Bool
    var isEnabled: Bool
    var lastExitCode: Int?
    var rawOutput: String
    var health: Health
}
```

```swift
// LaunchCrate/Services/ProcessRunner.swift
import Foundation

struct ProcessOutput: Equatable {
    let status: Int32
    let stdout: String
    let stderr: String
}

protocol ProcessRunning {
    func run(_ executable: String, arguments: [String]) throws -> ProcessOutput
}

struct ProcessRunner: ProcessRunning {
    func run(_ executable: String, arguments: [String]) throws -> ProcessOutput {
        let process = Process()
        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.executableURL = URL(filePath: executable)
        process.arguments = arguments
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe
        try process.run()
        process.waitUntilExit()
        return ProcessOutput(
            status: process.terminationStatus,
            stdout: String(data: stdoutPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? "",
            stderr: String(data: stderrPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        )
    }
}
```

```swift
// LaunchCrate/Services/PrivilegePolicy.swift
import Foundation

struct PrivilegePolicy {
    func canEdit(scope: ServiceScope) -> Bool {
        scope == .userAgent
    }

    func canControl(scope: ServiceScope) -> Bool {
        scope == .userAgent
    }
}
```

```swift
// LaunchCrate/Services/LaunchctlClient.swift
import Foundation

struct LaunchctlClient {
    var processRunner: ProcessRunning

    private func domain(for label: String, scope: ServiceScope) -> String {
        switch scope {
        case .userAgent, .localAgent:
            return "gui/501/\(label)"
        case .systemDaemon:
            return "system/\(label)"
        }
    }

    func status(for label: String, scope: ServiceScope) throws -> ServiceRuntimeState {
        let domain = domain(for: label, scope: scope)

        let output = try processRunner.run("/bin/launchctl", arguments: ["print", domain])
        let combined = output.stdout + output.stderr
        let loaded = combined.contains("state = running") || combined.contains("state = waiting")
        let exitCode = combined
            .split(separator: "\n")
            .first(where: { $0.contains("last exit code") })?
            .split(separator: "=")
            .last
            .flatMap { Int($0.trimmingCharacters(in: .whitespaces)) }

        return ServiceRuntimeState(
            isLoaded: loaded,
            isEnabled: output.status == 0,
            lastExitCode: exitCode,
            rawOutput: combined,
            health: exitCode == 0 ? .healthy : (exitCode == nil ? .unknown : .failed)
        )
    }

    func enable(label: String, scope: ServiceScope) throws {
        _ = try processRunner.run("/bin/launchctl", arguments: ["enable", domain(for: label, scope: scope)])
    }

    func disable(label: String, scope: ServiceScope) throws {
        _ = try processRunner.run("/bin/launchctl", arguments: ["disable", domain(for: label, scope: scope)])
    }

    func start(label: String, scope: ServiceScope) throws {
        _ = try processRunner.run("/bin/launchctl", arguments: ["kickstart", "-k", domain(for: label, scope: scope)])
    }

    func stop(label: String, scope: ServiceScope) throws {
        _ = try processRunner.run("/bin/launchctl", arguments: ["bootout", domain(for: label, scope: scope)])
    }

    func restart(label: String, scope: ServiceScope) throws {
        try stop(label: label, scope: scope)
        try start(label: label, scope: scope)
    }
}

final class StubProcessRunner: ProcessRunning {
    let outputs: [[String]: ProcessOutput]

    init(outputs: [[String]: ProcessOutput]) {
        self.outputs = outputs
    }

    func run(_ executable: String, arguments: [String]) throws -> ProcessOutput {
        let key = [executable] + arguments
        guard let output = outputs[key] else {
            throw NSError(domain: "StubProcessRunner", code: 1)
        }
        return output
    }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `xcodegen generate && xcodebuild test -scheme LaunchCrate -destination 'platform=macOS' -only-testing:LaunchCrateTests/LaunchctlClientTests`
Expected: PASS with `** TEST SUCCEEDED **`.

- [ ] **Step 5: Commit**

```bash
git add LaunchCrate/Models/ServiceRuntimeState.swift LaunchCrate/Services/ProcessRunner.swift LaunchCrate/Services/LaunchctlClient.swift LaunchCrate/Services/PrivilegePolicy.swift LaunchCrateTests/Services/LaunchctlClientTests.swift
git commit -m "feat: add launchctl integration and privilege gating"
```

### Task 5: Derive Diagnostics And Repository Results

**Files:**
- Create: `LaunchCrate/Models/ServiceDiagnostics.swift`
- Create: `LaunchCrate/Services/DiagnosticsEngine.swift`
- Create: `LaunchCrate/Services/LaunchdRepository.swift`
- Create: `LaunchCrateTests/Services/DiagnosticsEngineTests.swift`
- Create: `LaunchCrateTests/Services/LaunchdRepositoryTests.swift`

- [ ] **Step 1: Write the failing tests**

```swift
// LaunchCrateTests/Services/DiagnosticsEngineTests.swift
import XCTest
@testable import LaunchCrate

final class DiagnosticsEngineTests: XCTestCase {
    func testMissingExecutableProducesFriendlyCause() {
        let document = LaunchdPlistDocument(
            label: "com.example.failed",
            program: "/missing/tool",
            programArguments: [],
            runAtLoad: true,
            keepAlive: false,
            workingDirectory: nil,
            environmentVariables: [:],
            standardOutPath: nil,
            standardErrorPath: nil,
            startInterval: nil,
            unmappedValues: [:]
        )

        let report = DiagnosticsEngine(fileExists: { _ in false }).makeDiagnostics(document: document, runtime: .init(isLoaded: false, isEnabled: true, lastExitCode: 78, rawOutput: "last exit code = 78", health: .failed))

        XCTAssertEqual(report.summary, "Service failed to start")
        XCTAssertEqual(report.likelyCause, "The configured executable path does not exist.")
    }
}
```

```swift
// LaunchCrateTests/Services/LaunchdRepositoryTests.swift
import XCTest
@testable import LaunchCrate

final class LaunchdRepositoryTests: XCTestCase {
    func testRefreshServicesCombinesDiscoveryRuntimeAndDiagnostics() async throws {
        let document = LaunchdPlistDocument(
            label: "com.example.user",
            program: "/usr/bin/true",
            programArguments: ["/usr/bin/true"],
            runAtLoad: true,
            keepAlive: false,
            workingDirectory: nil,
            environmentVariables: [:],
            standardOutPath: nil,
            standardErrorPath: nil,
            startInterval: nil,
            unmappedValues: [:]
        )

        let discovered = [LaunchService(label: "com.example.user", scope: .userAgent, plistPath: "/Users/test/Library/LaunchAgents/com.example.user.plist", document: document)]
        let repository = LaunchdRepository(
            discovery: .mock(services: discovered),
            launchctl: .mock(state: .init(isLoaded: true, isEnabled: true, lastExitCode: 0, rawOutput: "state = running", health: .healthy)),
            diagnostics: DiagnosticsEngine(fileExists: { _ in true }),
            privilegePolicy: PrivilegePolicy()
        )

        let services = try await repository.refreshServices()

        XCTAssertEqual(services.first?.runtime.health, .healthy)
        XCTAssertEqual(services.first?.diagnostics.summary, "Service is healthy")
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `xcodegen generate && xcodebuild test -scheme LaunchCrate -destination 'platform=macOS' -only-testing:LaunchCrateTests/DiagnosticsEngineTests -only-testing:LaunchCrateTests/LaunchdRepositoryTests`
Expected: FAIL with compile errors for `DiagnosticsEngine`, `LaunchdRepository`, and `ServiceDiagnostics`.

- [ ] **Step 3: Write minimal implementation**

```swift
// LaunchCrate/Models/ServiceDiagnostics.swift
import Foundation

struct ServiceDiagnostics: Equatable {
    var summary: String
    var likelyCause: String
    var warnings: [String]
    var rawDetails: String
}

extension LaunchService {
    func with(runtime: ServiceRuntimeState, diagnostics: ServiceDiagnostics, canEdit: Bool, canControl: Bool) -> LaunchServiceRecord {
        LaunchServiceRecord(service: self, runtime: runtime, diagnostics: diagnostics, canEdit: canEdit, canControl: canControl)
    }
}

struct LaunchServiceRecord: Identifiable, Equatable {
    let service: LaunchService
    let runtime: ServiceRuntimeState
    let diagnostics: ServiceDiagnostics
    let canEdit: Bool
    let canControl: Bool

    var id: String { service.id }
    var label: String { service.label }
    var scope: ServiceScope { service.scope }
    var plistPath: String { service.plistPath }
    var document: LaunchdPlistDocument { service.document }
}
```

```swift
// LaunchCrate/Services/DiagnosticsEngine.swift
import Foundation

struct DiagnosticsEngine {
    var fileExists: (String) -> Bool

    func makeDiagnostics(document: LaunchdPlistDocument, runtime: ServiceRuntimeState) -> ServiceDiagnostics {
        if let program = document.program, !fileExists(program) {
            return ServiceDiagnostics(
                summary: "Service failed to start",
                likelyCause: "The configured executable path does not exist.",
                warnings: ["Update the executable path before retrying."],
                rawDetails: runtime.rawOutput
            )
        }

        if runtime.health == .healthy {
            return ServiceDiagnostics(
                summary: "Service is healthy",
                likelyCause: "No obvious problems were detected.",
                warnings: [],
                rawDetails: runtime.rawOutput
            )
        }

        return ServiceDiagnostics(
            summary: "Service needs attention",
            likelyCause: "launchctl reported an unhealthy state.",
            warnings: ["Review the raw output for more detail."],
            rawDetails: runtime.rawOutput
        )
    }
}
```

```swift
// LaunchCrate/Services/LaunchdRepository.swift
import Foundation

struct LaunchdRepository {
    var discovery: ServiceDiscovery
    var launchctl: LaunchctlClient
    var diagnostics: DiagnosticsEngine
    var privilegePolicy: PrivilegePolicy

    func refreshServices() async throws -> [LaunchServiceRecord] {
        let services = try discovery.discoverServices()
        return try services.map { service in
            let runtime = try launchctl.status(for: service.label, scope: service.scope)
            let report = diagnostics.makeDiagnostics(document: service.document, runtime: runtime)
            return service.with(
                runtime: runtime,
                diagnostics: report,
                canEdit: privilegePolicy.canEdit(scope: service.scope),
                canControl: privilegePolicy.canControl(scope: service.scope)
            )
        }
    }
}

extension ServiceDiscovery {
    static func mock(services: [LaunchService]) -> ServiceDiscovery {
        ServiceDiscovery(fileManager: MockDiscoveryFileManager(services: services), codec: LaunchdPlistCodec())
    }
}

extension LaunchctlClient {
    static func mock(state: ServiceRuntimeState) -> LaunchctlClient {
        LaunchctlClient(processRunner: StaticProcessRunner(state: state))
    }
}

final class MockDiscoveryFileManager: FileManaging {
    let services: [LaunchService]
    init(services: [LaunchService]) { self.services = services }
    func contentsOfDirectory(atPath path: String) throws -> [String] { services.filter { $0.scope.plistDirectory.path() == path }.map { URL(filePath: $0.plistPath).lastPathComponent } }
    func contents(atPath path: String) -> Data? { try? LaunchdPlistCodec().encode(services.first { $0.plistPath == path }!.document) }
}

final class StaticProcessRunner: ProcessRunning {
    let state: ServiceRuntimeState
    init(state: ServiceRuntimeState) { self.state = state }
    func run(_ executable: String, arguments: [String]) throws -> ProcessOutput {
        ProcessOutput(status: 0, stdout: state.rawOutput, stderr: "")
    }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `xcodegen generate && xcodebuild test -scheme LaunchCrate -destination 'platform=macOS' -only-testing:LaunchCrateTests/DiagnosticsEngineTests -only-testing:LaunchCrateTests/LaunchdRepositoryTests`
Expected: PASS with `** TEST SUCCEEDED **`.

- [ ] **Step 5: Commit**

```bash
git add LaunchCrate/Models/ServiceDiagnostics.swift LaunchCrate/Services/DiagnosticsEngine.swift LaunchCrate/Services/LaunchdRepository.swift LaunchCrateTests/Services/DiagnosticsEngineTests.swift LaunchCrateTests/Services/LaunchdRepositoryTests.swift
git commit -m "feat: derive diagnostics from launchd state"
```

### Task 6: Build Preferences And Services List View Models

**Files:**
- Create: `LaunchCrate/Services/PreferencesStore.swift`
- Create: `LaunchCrate/ViewModels/ServicesListViewModel.swift`
- Create: `LaunchCrate/ViewModels/PreferencesViewModel.swift`
- Create: `LaunchCrateTests/ViewModels/ServicesListViewModelTests.swift`
- Create: `LaunchCrateTests/ViewModels/PreferencesViewModelTests.swift`
- Modify: `LaunchCrate/Models/AppPreferences.swift`
- Modify: `LaunchCrate/App/AppModel.swift`

- [ ] **Step 1: Write the failing tests**

```swift
// LaunchCrateTests/ViewModels/ServicesListViewModelTests.swift
import XCTest
@testable import LaunchCrate

final class ServicesListViewModelTests: XCTestCase {
    func testFailedFilterKeepsOnlyUnhealthyRecords() {
        let healthy = makeRecord(label: "healthy", health: .healthy)
        let failed = makeRecord(label: "failed", health: .failed)
        let model = ServicesListViewModel(records: [healthy, failed])

        model.sidebarSelection = .failed

        XCTAssertEqual(model.visibleRecords.map(\.label), ["failed"])
    }
}

private func makeRecord(label: String, health: ServiceRuntimeState.Health) -> LaunchServiceRecord {
    let document = LaunchdPlistDocument(
        label: label,
        program: "/usr/bin/true",
        programArguments: ["/usr/bin/true"],
        runAtLoad: true,
        keepAlive: false,
        workingDirectory: nil,
        environmentVariables: [:],
        standardOutPath: nil,
        standardErrorPath: nil,
        startInterval: nil,
        unmappedValues: [:]
    )

    return LaunchService(label: label, scope: .userAgent, plistPath: "/tmp/\(label).plist", document: document).with(
        runtime: .init(isLoaded: health == .healthy, isEnabled: true, lastExitCode: health == .failed ? 78 : 0, rawOutput: "state = running", health: health),
        diagnostics: .init(summary: health == .healthy ? "Service is healthy" : "Service needs attention", likelyCause: "Test fixture", warnings: [], rawDetails: "state = running"),
        canEdit: true,
        canControl: true
    )
}
```

```swift
// LaunchCrateTests/ViewModels/PreferencesViewModelTests.swift
import XCTest
@testable import LaunchCrate

final class PreferencesViewModelTests: XCTestCase {
    func testToggleAdvancedFieldsPersistsValue() {
        let store = InMemoryPreferencesStore()
        let model = PreferencesViewModel(store: store)

        model.showAdvancedFields = true
        model.save()

        XCTAssertTrue(store.savedPreferences?.showAdvancedFields == true)
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `xcodegen generate && xcodebuild test -scheme LaunchCrate -destination 'platform=macOS' -only-testing:LaunchCrateTests/ServicesListViewModelTests -only-testing:LaunchCrateTests/PreferencesViewModelTests`
Expected: FAIL with compile errors for `ServicesListViewModel`, `PreferencesViewModel`, and `PreferencesStore`.

- [ ] **Step 3: Write minimal implementation**

```swift
// LaunchCrate/Models/AppPreferences.swift
import Foundation

struct AppPreferences: Equatable, Codable {
    enum SortMode: String, Codable, CaseIterable {
        case label
        case health
    }

    var showAdvancedFields = false
    var sortMode: SortMode = .label
    var defaultScope: ServiceScope? = nil
    var verboseDiagnostics = false
}
```

```swift
// LaunchCrate/Services/PreferencesStore.swift
import Foundation

protocol PreferencesStoring {
    func load() -> AppPreferences
    func save(_ preferences: AppPreferences)
}

struct PreferencesStore: PreferencesStoring {
    private let defaults = UserDefaults.standard
    private let key = "appPreferences"

    func load() -> AppPreferences {
        guard let data = defaults.data(forKey: key), let preferences = try? JSONDecoder().decode(AppPreferences.self, from: data) else {
            return AppPreferences()
        }
        return preferences
    }

    func save(_ preferences: AppPreferences) {
        defaults.set(try? JSONEncoder().encode(preferences), forKey: key)
    }
}

final class InMemoryPreferencesStore: PreferencesStoring {
    var savedPreferences: AppPreferences?
    func load() -> AppPreferences { savedPreferences ?? AppPreferences() }
    func save(_ preferences: AppPreferences) { savedPreferences = preferences }
}
```

```swift
// LaunchCrate/ViewModels/ServicesListViewModel.swift
import Foundation
import Observation

@Observable
final class ServicesListViewModel {
    var records: [LaunchServiceRecord]
    var searchText = ""
    var sidebarSelection: AppModel.SidebarSelection = .allServices

    init(records: [LaunchServiceRecord] = []) {
        self.records = records
    }

    var visibleRecords: [LaunchServiceRecord] {
        records.filter { record in
            switch sidebarSelection {
            case .failed:
                return record.runtime.health == .failed
            case .userAgents:
                return record.scope == .userAgent
            case .localAgents:
                return record.scope == .localAgent
            case .systemDaemons:
                return record.scope == .systemDaemon
            case .allServices, .preferences:
                return true
            }
        }
        .filter { searchText.isEmpty || $0.label.localizedCaseInsensitiveContains(searchText) }
        .sorted { $0.label < $1.label }
    }
}
```

```swift
// LaunchCrate/ViewModels/PreferencesViewModel.swift
import Foundation
import Observation

@Observable
final class PreferencesViewModel {
    private let store: PreferencesStoring
    var showAdvancedFields: Bool
    var sortMode: AppPreferences.SortMode

    init(store: PreferencesStoring) {
        self.store = store
        let preferences = store.load()
        self.showAdvancedFields = preferences.showAdvancedFields
        self.sortMode = preferences.sortMode
    }

    func save() {
        store.save(AppPreferences(showAdvancedFields: showAdvancedFields, sortMode: sortMode, defaultScope: nil, verboseDiagnostics: false))
    }
}
```

```swift
// LaunchCrate/App/AppModel.swift
import Foundation
import Observation

@Observable
final class AppModel {
    enum SidebarSelection: Hashable {
        case allServices
        case userAgents
        case localAgents
        case systemDaemons
        case failed
        case preferences
    }

    var sidebarSelection: SidebarSelection = .allServices
    var preferences: AppPreferences

    init(preferencesStore: PreferencesStoring = PreferencesStore()) {
        self.preferences = preferencesStore.load()
    }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `xcodegen generate && xcodebuild test -scheme LaunchCrate -destination 'platform=macOS' -only-testing:LaunchCrateTests/ServicesListViewModelTests -only-testing:LaunchCrateTests/PreferencesViewModelTests`
Expected: PASS with `** TEST SUCCEEDED **`.

- [ ] **Step 5: Commit**

```bash
git add LaunchCrate/App/AppModel.swift LaunchCrate/Models/AppPreferences.swift LaunchCrate/Services/PreferencesStore.swift LaunchCrate/ViewModels/ServicesListViewModel.swift LaunchCrate/ViewModels/PreferencesViewModel.swift LaunchCrateTests/ViewModels/ServicesListViewModelTests.swift LaunchCrateTests/ViewModels/PreferencesViewModelTests.swift
git commit -m "feat: add preferences and list view models"
```

### Task 7: Build The Services Window And Inspector UI

**Files:**
- Create: `LaunchCrate/Support/PreviewFixtures.swift`
- Create: `LaunchCrate/ViewModels/ServiceInspectorViewModel.swift`
- Create: `LaunchCrate/Views/SidebarView.swift`
- Create: `LaunchCrate/Views/ServicesTableView.swift`
- Create: `LaunchCrate/Views/ServiceInspectorView.swift`
- Create: `LaunchCrate/Views/DiagnosticsPanelView.swift`
- Modify: `LaunchCrate/Views/ServicesWindowView.swift`
- Create: `LaunchCrateTests/ViewModels/ServiceInspectorViewModelTests.swift`

- [ ] **Step 1: Write the failing test**

```swift
// LaunchCrateTests/ViewModels/ServiceInspectorViewModelTests.swift
import XCTest
@testable import LaunchCrate

final class ServiceInspectorViewModelTests: XCTestCase {
    func testWarningBannerAppearsWhenControlIsUnavailable() {
        let record = sampleRecord(label: "com.example.daemon", scope: .systemDaemon, health: .warning, canEdit: false, canControl: false)
        let model = ServiceInspectorViewModel(record: record)

        XCTAssertEqual(model.warningBanner, "Control actions are unavailable for this scope until privileged support is implemented.")
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `xcodegen generate && xcodebuild test -scheme LaunchCrate -destination 'platform=macOS' -only-testing:LaunchCrateTests/ServiceInspectorViewModelTests`
Expected: FAIL with compile errors for `ServiceInspectorViewModel` and `sampleRecord`.

- [ ] **Step 3: Write minimal implementation**

```swift
// LaunchCrate/Support/PreviewFixtures.swift
import Foundation

func sampleRecord(
    label: String,
    scope: ServiceScope = .userAgent,
    health: ServiceRuntimeState.Health = .healthy,
    canEdit: Bool = true,
    canControl: Bool = true
) -> LaunchServiceRecord {
    let document = LaunchdPlistDocument(
        label: label,
        program: "/usr/bin/true",
        programArguments: ["/usr/bin/true"],
        runAtLoad: true,
        keepAlive: false,
        workingDirectory: nil,
        environmentVariables: [:],
        standardOutPath: "/tmp/out.log",
        standardErrorPath: "/tmp/err.log",
        startInterval: nil,
        unmappedValues: [:]
    )

    return LaunchService(label: label, scope: scope, plistPath: "/tmp/\(label).plist", document: document).with(
        runtime: .init(isLoaded: health == .healthy, isEnabled: true, lastExitCode: health == .failed ? 78 : 0, rawOutput: "state = running", health: health),
        diagnostics: .init(summary: health == .healthy ? "Service is healthy" : "Service needs attention", likelyCause: "Preview only", warnings: [], rawDetails: "state = running"),
        canEdit: canEdit,
        canControl: canControl
    )
}
```

```swift
// LaunchCrate/ViewModels/ServiceInspectorViewModel.swift
import Foundation
import Observation

@Observable
final class ServiceInspectorViewModel {
    enum Tab: String, CaseIterable {
        case overview
        case diagnostics
    }

    var record: LaunchServiceRecord
    var selectedTab: Tab = .overview

    init(record: LaunchServiceRecord) {
        self.record = record
    }

    var warningBanner: String? {
        guard !record.canControl else { return nil }
        return "Control actions are unavailable for this scope until privileged support is implemented."
    }
}
```

```swift
// LaunchCrate/Views/ServicesWindowView.swift
import SwiftUI

struct ServicesWindowView: View {
    @Bindable var model: AppModel
    @State private var listModel = ServicesListViewModel(records: [sampleRecord(label: "com.example.backup")])

    var body: some View {
        NavigationSplitView {
            SidebarView(selection: $model.sidebarSelection)
        } content: {
            ServicesTableView(model: listModel)
        } detail: {
            ServiceInspectorView(model: ServiceInspectorViewModel(record: listModel.visibleRecords.first!))
        }
        .frame(minWidth: 1200, minHeight: 720)
    }
}
```

```swift
// LaunchCrate/Views/SidebarView.swift
import SwiftUI

struct SidebarView: View {
    @Binding var selection: AppModel.SidebarSelection

    var body: some View {
        List(selection: $selection) {
            Text("All Services").tag(AppModel.SidebarSelection.allServices)
            Text("User Agents").tag(AppModel.SidebarSelection.userAgents)
            Text("Local Agents").tag(AppModel.SidebarSelection.localAgents)
            Text("System Daemons").tag(AppModel.SidebarSelection.systemDaemons)
            Text("Failed").tag(AppModel.SidebarSelection.failed)
            Text("Preferences").tag(AppModel.SidebarSelection.preferences)
        }
        .navigationTitle("LaunchCrate")
    }
}
```

```swift
// LaunchCrate/Views/ServicesTableView.swift
import SwiftUI

struct ServicesTableView: View {
    @Bindable var model: ServicesListViewModel

    var body: some View {
        Table(model.visibleRecords) {
            TableColumn("Label", value: \.label)
            TableColumn("Path") { Text($0.plistPath).font(.system(.body, design: .monospaced)) }
        }
        .searchable(text: $model.searchText)
    }
}
```

```swift
// LaunchCrate/Views/ServiceInspectorView.swift
import SwiftUI

struct ServiceInspectorView: View {
    @Bindable var model: ServiceInspectorViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(model.record.label).font(.title2.weight(.semibold))
            if let warningBanner = model.warningBanner {
                Text(warningBanner).foregroundStyle(.orange)
            }
            Picker("Tab", selection: $model.selectedTab) {
                Text("Overview").tag(ServiceInspectorViewModel.Tab.overview)
                Text("Diagnostics").tag(ServiceInspectorViewModel.Tab.diagnostics)
            }
            .pickerStyle(.segmented)

            if model.selectedTab == .diagnostics {
                DiagnosticsPanelView(record: model.record)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Text(model.record.diagnostics.summary)
                    Text(model.record.plistPath).font(.system(.body, design: .monospaced))
                }
            }
            Spacer()
        }
        .padding(24)
    }
}
```

```swift
// LaunchCrate/Views/DiagnosticsPanelView.swift
import SwiftUI

struct DiagnosticsPanelView: View {
    let record: LaunchServiceRecord

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(record.diagnostics.summary).font(.headline)
            Text(record.diagnostics.likelyCause)
            Text(record.diagnostics.rawDetails)
                .font(.system(.body, design: .monospaced))
                .textSelection(.enabled)
        }
    }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `xcodegen generate && xcodebuild test -scheme LaunchCrate -destination 'platform=macOS' -only-testing:LaunchCrateTests/ServiceInspectorViewModelTests`
Expected: PASS with `** TEST SUCCEEDED **`.

- [ ] **Step 5: Commit**

```bash
git add LaunchCrate/Support/PreviewFixtures.swift LaunchCrate/ViewModels/ServiceInspectorViewModel.swift LaunchCrate/Views/ServicesWindowView.swift LaunchCrate/Views/SidebarView.swift LaunchCrate/Views/ServicesTableView.swift LaunchCrate/Views/ServiceInspectorView.swift LaunchCrate/Views/DiagnosticsPanelView.swift LaunchCrateTests/ViewModels/ServiceInspectorViewModelTests.swift
git commit -m "feat: add services window and inspector UI"
```

### Task 8: Build Guided Editing And Create-Service Flow

**Files:**
- Create: `LaunchCrate/ViewModels/ServiceEditorViewModel.swift`
- Create: `LaunchCrate/Views/ServiceEditorView.swift`
- Create: `LaunchCrate/Views/CreateServiceView.swift`
- Modify: `LaunchCrate/Services/LaunchdRepository.swift`
- Create: `LaunchCrateTests/ViewModels/ServiceEditorViewModelTests.swift`

- [ ] **Step 1: Write the failing tests**

```swift
// LaunchCrateTests/ViewModels/ServiceEditorViewModelTests.swift
import XCTest
@testable import LaunchCrate

final class ServiceEditorViewModelTests: XCTestCase {
    func testValidationRequiresLabelAndExecutable() {
        let model = ServiceEditorViewModel(record: nil, privilegePolicy: PrivilegePolicy())

        model.label = ""
        model.program = ""

        XCTAssertEqual(model.validationMessage, "Label and executable path are required.")
        XCTAssertFalse(model.canSave)
    }

    func testSystemScopeShowsReadOnlyWarning() {
        let model = ServiceEditorViewModel(record: sampleRecord(label: "com.example.system", scope: .systemDaemon, canEdit: false), privilegePolicy: PrivilegePolicy())

        XCTAssertEqual(model.scopeWarning, "Editing is currently limited to user LaunchAgents.")
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `xcodegen generate && xcodebuild test -scheme LaunchCrate -destination 'platform=macOS' -only-testing:LaunchCrateTests/ServiceEditorViewModelTests`
Expected: FAIL with compile errors for `ServiceEditorViewModel`.

- [ ] **Step 3: Write minimal implementation**

```swift
// LaunchCrate/ViewModels/ServiceEditorViewModel.swift
import Foundation
import Observation

@Observable
final class ServiceEditorViewModel {
    let existingRecord: LaunchServiceRecord?
    private let privilegePolicy: PrivilegePolicy

    var label: String
    var program: String
    var arguments: String
    var runAtLoad: Bool
    var keepAlive: Bool
    var standardOutPath: String
    var standardErrorPath: String

    init(record: LaunchServiceRecord?, privilegePolicy: PrivilegePolicy) {
        self.existingRecord = record
        self.privilegePolicy = privilegePolicy
        self.label = record?.document.label ?? ""
        self.program = record?.document.program ?? ""
        self.arguments = record?.document.programArguments.joined(separator: " ") ?? ""
        self.runAtLoad = record?.document.runAtLoad ?? true
        self.keepAlive = record?.document.keepAlive ?? false
        self.standardOutPath = record?.document.standardOutPath ?? ""
        self.standardErrorPath = record?.document.standardErrorPath ?? ""
    }

    var validationMessage: String? {
        guard !label.trimmingCharacters(in: .whitespaces).isEmpty,
              !program.trimmingCharacters(in: .whitespaces).isEmpty else {
            return "Label and executable path are required."
        }
        return nil
    }

    var canSave: Bool {
        validationMessage == nil && privilegePolicy.canEdit(scope: existingRecord?.scope ?? .userAgent)
    }

    var scopeWarning: String? {
        guard !(existingRecord.map { privilegePolicy.canEdit(scope: $0.scope) } ?? true) else { return nil }
        return "Editing is currently limited to user LaunchAgents."
    }

    var rawPreview: String {
        let data = try? LaunchdPlistCodec().encode(builtDocument)
        return String(data: data ?? Data(), encoding: .utf8) ?? ""
    }

    var builtDocument: LaunchdPlistDocument {
        let argumentsList = arguments.split(separator: " ").map(String.init)
        return LaunchdPlistDocument(
            label: label,
            program: program,
            programArguments: argumentsList,
            runAtLoad: runAtLoad,
            keepAlive: keepAlive,
            workingDirectory: nil,
            environmentVariables: [:],
            standardOutPath: standardOutPath.isEmpty ? nil : standardOutPath,
            standardErrorPath: standardErrorPath.isEmpty ? nil : standardErrorPath,
            startInterval: nil,
            unmappedValues: existingRecord?.document.unmappedValues ?? [:]
        )
    }
}
```

```swift
// LaunchCrate/Views/ServiceEditorView.swift
import SwiftUI

struct ServiceEditorView: View {
    @Bindable var model: ServiceEditorViewModel

    var body: some View {
        HStack(spacing: 24) {
            Form {
                TextField("Label", text: $model.label)
                TextField("Executable Path", text: $model.program)
                TextField("Arguments", text: $model.arguments)
                Toggle("Run At Load", isOn: $model.runAtLoad)
                Toggle("Keep Alive", isOn: $model.keepAlive)
                TextField("Standard Out", text: $model.standardOutPath)
                TextField("Standard Error", text: $model.standardErrorPath)
            }

            TextEditor(text: .constant(model.rawPreview))
                .font(.system(.body, design: .monospaced))
        }
        .overlay(alignment: .topLeading) {
            if let scopeWarning = model.scopeWarning {
                Text(scopeWarning).foregroundStyle(.orange)
            }
        }
    }
}
```

```swift
// LaunchCrate/Views/CreateServiceView.swift
import SwiftUI

struct CreateServiceView: View {
    let onCreate: (LaunchdPlistDocument) -> Void
    @State private var model = ServiceEditorViewModel(record: nil, privilegePolicy: PrivilegePolicy())

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Create LaunchAgent").font(.title2.weight(.semibold))
            ServiceEditorView(model: model)
            HStack {
                Spacer()
                Button("Create LaunchAgent") { onCreate(model.builtDocument) }
                    .disabled(!model.canSave)
            }
        }
        .padding(24)
    }
}
```

```swift
// LaunchCrate/Services/LaunchdRepository.swift
import Foundation

extension LaunchdRepository {
    func saveUserAgent(document: LaunchdPlistDocument) throws {
        let url = ServiceScope.userAgent.plistDirectory.appending(path: "\(document.label).plist")
        let data = try LaunchdPlistCodec().encode(document)
        try data.write(to: url, options: .atomic)
    }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `xcodegen generate && xcodebuild test -scheme LaunchCrate -destination 'platform=macOS' -only-testing:LaunchCrateTests/ServiceEditorViewModelTests`
Expected: PASS with `** TEST SUCCEEDED **`.

- [ ] **Step 5: Commit**

```bash
git add LaunchCrate/ViewModels/ServiceEditorViewModel.swift LaunchCrate/Views/ServiceEditorView.swift LaunchCrate/Views/CreateServiceView.swift LaunchCrate/Services/LaunchdRepository.swift LaunchCrateTests/ViewModels/ServiceEditorViewModelTests.swift
git commit -m "feat: add guided create and edit workflow"
```

### Task 9: Wire Live Refresh, Control Actions, And Preferences Screen

**Files:**
- Create: `LaunchCrate/Views/PreferencesView.swift`
- Modify: `LaunchCrate/App/AppModel.swift`
- Modify: `LaunchCrate/ViewModels/ServiceInspectorViewModel.swift`
- Modify: `LaunchCrate/ViewModels/ServicesListViewModel.swift`
- Modify: `LaunchCrate/Views/ServicesWindowView.swift`
- Modify: `LaunchCrate/Views/ServiceInspectorView.swift`
- Create: `LaunchCrateTests/Services/EndToEndSmokeTests.swift`

- [ ] **Step 1: Write the failing smoke test**

```swift
// LaunchCrateTests/Services/EndToEndSmokeTests.swift
import XCTest
@testable import LaunchCrate

final class EndToEndSmokeTests: XCTestCase {
    func testAppModelRefreshesRecordsIntoListViewModel() async throws {
        let repository = LaunchdRepository(
            discovery: .mock(services: [LaunchService(label: "com.example.user", scope: .userAgent, plistPath: "/tmp/com.example.user.plist", document: LaunchdPlistDocument(label: "com.example.user", program: "/usr/bin/true", programArguments: ["/usr/bin/true"], runAtLoad: true, keepAlive: false, workingDirectory: nil, environmentVariables: [:], standardOutPath: nil, standardErrorPath: nil, startInterval: nil, unmappedValues: [:]))]),
            launchctl: .mock(state: .init(isLoaded: true, isEnabled: true, lastExitCode: 0, rawOutput: "state = running", health: .healthy)),
            diagnostics: DiagnosticsEngine(fileExists: { _ in true }),
            privilegePolicy: PrivilegePolicy()
        )
        let model = AppModel(repository: repository, preferencesStore: InMemoryPreferencesStore())

        try await model.refresh()

        XCTAssertEqual(model.listViewModel.visibleRecords.map(\.label), ["com.example.user"])
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `xcodegen generate && xcodebuild test -scheme LaunchCrate -destination 'platform=macOS' -only-testing:LaunchCrateTests/EndToEndSmokeTests`
Expected: FAIL with compile errors for `AppModel(repository:preferencesStore:)` and `refresh()`.

- [ ] **Step 3: Write minimal implementation**

```swift
// LaunchCrate/App/AppModel.swift
import Foundation
import Observation

@Observable
final class AppModel {
    enum SidebarSelection: Hashable {
        case allServices
        case userAgents
        case localAgents
        case systemDaemons
        case failed
        case preferences
    }

    let repository: LaunchdRepository
    let preferencesStore: PreferencesStoring
    var sidebarSelection: SidebarSelection = .allServices
    var preferences: AppPreferences
    var listViewModel = ServicesListViewModel()
    var selectedRecord: LaunchServiceRecord?

    init(repository: LaunchdRepository = LaunchdRepository(discovery: ServiceDiscovery(codec: LaunchdPlistCodec()), launchctl: LaunchctlClient(processRunner: ProcessRunner()), diagnostics: DiagnosticsEngine(fileExists: { FileManager.default.fileExists(atPath: $0) }), privilegePolicy: PrivilegePolicy()), preferencesStore: PreferencesStoring = PreferencesStore()) {
        self.repository = repository
        self.preferencesStore = preferencesStore
        self.preferences = preferencesStore.load()
    }

    func refresh() async throws {
        let records = try await repository.refreshServices()
        listViewModel.records = records
        selectedRecord = records.first
    }
}
```

```swift
// LaunchCrate/ViewModels/ServiceInspectorViewModel.swift
import Foundation
import Observation

@Observable
final class ServiceInspectorViewModel {
    enum Action {
        case enable
        case disable
        case start
        case stop
        case restart
    }

    enum Tab: String, CaseIterable {
        case overview
        case diagnostics
    }

    private let launchctl: LaunchctlClient?
    var record: LaunchServiceRecord
    var selectedTab: Tab = .overview

    init(record: LaunchServiceRecord, launchctl: LaunchctlClient? = nil) {
        self.record = record
        self.launchctl = launchctl
    }

    var warningBanner: String? {
        guard !record.canControl else { return nil }
        return "Control actions are unavailable for this scope until privileged support is implemented."
    }

    func perform(_ action: Action) throws {
        guard record.canControl else { return }
        switch action {
        case .enable:
            try launchctl?.enable(label: record.label, scope: record.scope)
        case .disable:
            try launchctl?.disable(label: record.label, scope: record.scope)
        case .start:
            try launchctl?.start(label: record.label, scope: record.scope)
        case .stop:
            try launchctl?.stop(label: record.label, scope: record.scope)
        case .restart:
            try launchctl?.restart(label: record.label, scope: record.scope)
        }
    }
}
```

```swift
// LaunchCrate/Views/PreferencesView.swift
import SwiftUI

struct PreferencesView: View {
    @Bindable var model: PreferencesViewModel

    var body: some View {
        Form {
            Toggle("Show advanced fields", isOn: $model.showAdvancedFields)
            Picker("Sort services", selection: $model.sortMode) {
                ForEach(AppPreferences.SortMode.allCases, id: \.self) { mode in
                    Text(mode.rawValue.capitalized).tag(mode)
                }
            }
        }
        .padding(24)
    }
}
```

```swift
// LaunchCrate/Views/ServiceInspectorView.swift
import SwiftUI

struct ServiceInspectorView: View {
    @Bindable var model: ServiceInspectorViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(model.record.label).font(.title2.weight(.semibold))
            if let warningBanner = model.warningBanner {
                Text(warningBanner).foregroundStyle(.orange)
            }
            HStack {
                Button("Enable") { try? model.perform(.enable) }
                Button("Disable") { try? model.perform(.disable) }
                Button("Start") { try? model.perform(.start) }
                Button("Stop") { try? model.perform(.stop) }
                Button("Restart") { try? model.perform(.restart) }
            }
            Picker("Tab", selection: $model.selectedTab) {
                Text("Overview").tag(ServiceInspectorViewModel.Tab.overview)
                Text("Diagnostics").tag(ServiceInspectorViewModel.Tab.diagnostics)
            }
            .pickerStyle(.segmented)

            if model.selectedTab == .diagnostics {
                DiagnosticsPanelView(record: model.record)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Text(model.record.diagnostics.summary)
                    Text(model.record.plistPath).font(.system(.body, design: .monospaced))
                }
            }
            Spacer()
        }
        .padding(24)
    }
}
```

```swift
// LaunchCrate/Views/ServicesWindowView.swift
import SwiftUI

struct ServicesWindowView: View {
    @Bindable var model: AppModel
    @State private var preferencesModel = PreferencesViewModel(store: PreferencesStore())
    @State private var showingCreateSheet = false

    var body: some View {
        NavigationSplitView {
            SidebarView(selection: $model.sidebarSelection)
        } content: {
            if model.sidebarSelection == .preferences {
                PreferencesView(model: preferencesModel)
            } else {
                ServicesTableView(model: model.listViewModel)
            }
        } detail: {
            if let record = model.selectedRecord {
                ServiceInspectorView(model: ServiceInspectorViewModel(record: record, launchctl: model.repository.launchctl))
            } else {
                Text("Select a service")
            }
        }
        .task { try? await model.refresh() }
        .onChange(of: model.sidebarSelection) { _, newValue in
            model.listViewModel.sidebarSelection = newValue
        }
        .toolbar {
            ToolbarItem {
                Button {
                    showingCreateSheet = true
                } label: {
                    Label("Create Service", systemImage: "plus")
                }
            }
        }
        .sheet(isPresented: $showingCreateSheet) {
            CreateServiceView { document in
                try? model.repository.saveUserAgent(document: document)
                showingCreateSheet = false
                Task { try? await model.refresh() }
            }
            .frame(minWidth: 960, minHeight: 640)
        }
        .frame(minWidth: 1200, minHeight: 720)
    }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `xcodegen generate && xcodebuild test -scheme LaunchCrate -destination 'platform=macOS' -only-testing:LaunchCrateTests/EndToEndSmokeTests && xcodebuild build -scheme LaunchCrate -destination 'platform=macOS'`
Expected: PASS with `** TEST SUCCEEDED **` followed by `** BUILD SUCCEEDED **`.

- [ ] **Step 5: Commit**

```bash
git add LaunchCrate/App/AppModel.swift LaunchCrate/ViewModels/ServiceInspectorViewModel.swift LaunchCrate/Views/PreferencesView.swift LaunchCrate/Views/ServicesWindowView.swift LaunchCrate/Views/ServiceInspectorView.swift LaunchCrateTests/Services/EndToEndSmokeTests.swift
git commit -m "feat: wire live refresh and service actions"
```

## Spec Coverage Check

- Browsing and inspecting services is covered by Tasks 3, 5, 6, and 7.
- Control actions and scope gating are covered by Tasks 4 and 9.
- Guided creation and editing with raw plist preview is covered by Task 8.
- Diagnostics and friendly failure summaries are covered by Tasks 5 and 7.
- Preferences persistence and compact app settings are covered by Tasks 6 and 9.
- User-agent-first mutation support with system-scope read-only behavior is covered by Tasks 4, 5, 8, and 9.

## Self-Review Notes

- Placeholder scan: no `TODO`, `TBD`, or deferred implementation markers remain.
- Type consistency: the plan consistently uses `LaunchServiceRecord`, `ServiceRuntimeState`, `ServiceDiagnostics`, and `PrivilegePolicy` across later tasks.
- Scope check: the plan stays inside one product boundary and does not add import/export, remote management, or privileged helper work.
