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
    var startCalendarInterval: LaunchdCalendarInterval? = nil
    var unmappedValues: [String: AnyHashable]
    /// The parsed plist this document was decoded from; lets encode keep untouched keys exactly as read.
    var sourceProperties: NSDictionary?
}

/// One `StartCalendarInterval` dictionary entry; nil components mean "any" and are omitted on encode.
struct LaunchdCalendarInterval: Equatable {
    var minute: Int?
    var hour: Int?
    var weekday: Int?
    var day: Int?
    var month: Int?
}
