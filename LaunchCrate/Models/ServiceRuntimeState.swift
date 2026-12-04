import Foundation

struct ServiceRuntimeState: Equatable {
    enum Status: Equatable {
        /// Not loaded into launchd (`launchctl print` exits 113).
        case stopped
        case running
        /// Loaded and not running, after a clean exit or before the first run.
        case idle
        /// Loaded and not running after a non-zero exit or a terminating signal.
        case failed
    }

    var status: Status
    var isDisabled = false
    var lastExitCode: Int? = nil
    var lastTerminatingSignal: String? = nil
    var rawOutput = ""

    var isLoaded: Bool { status != .stopped }
}
