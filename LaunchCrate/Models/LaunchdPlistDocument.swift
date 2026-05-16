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
