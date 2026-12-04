import Foundation

/// Names for launchd job exit codes and terminating signals.
enum ExitStatusMeaning {
    private static let sysexits: [Int: String] = [
        64: "EX_USAGE: command line usage error",
        65: "EX_DATAERR: data format error",
        66: "EX_NOINPUT: cannot open input",
        67: "EX_NOUSER: addressee unknown",
        68: "EX_NOHOST: host name unknown",
        69: "EX_UNAVAILABLE: service unavailable",
        70: "EX_SOFTWARE: internal software error",
        71: "EX_OSERR: system error",
        72: "EX_OSFILE: critical OS file missing",
        73: "EX_CANTCREAT: can't create output file",
        74: "EX_IOERR: input/output error",
        75: "EX_TEMPFAIL: temporary failure",
        76: "EX_PROTOCOL: remote error in protocol",
        77: "EX_NOPERM: permission denied",
        78: "EX_CONFIG: configuration error",
    ]

    // Darwin signal numbering, 1...31.
    private static let signalNames = [
        "HUP", "INT", "QUIT", "ILL", "TRAP", "ABRT", "EMT", "FPE", "KILL", "BUS", "SEGV", "SYS", "PIPE", "ALRM", "TERM",
        "URG", "STOP", "TSTP", "CONT", "CHLD", "TTIN", "TTOU", "IO", "XCPU", "XFSZ", "VTALRM", "PROF", "WINCH", "INFO", "USR1", "USR2",
    ]

    static func describe(exitCode: Int) -> String? {
        switch exitCode {
        case 126: "command found but not executable"
        case 127: "command not found"
        case 129...159: signalName(exitCode - 128).map { "killed by signal \($0)" }
        default: sysexits[exitCode]
        }
    }

    static func signalName(_ number: Int) -> String? {
        signalNames.indices.contains(number - 1) ? "SIG\(signalNames[number - 1])" : nil
    }

    /// Reads launchctl's `"Terminated: 15"` form; returns the input unchanged if it has no signal number.
    static func describe(terminatingSignal: String) -> String {
        let number = terminatingSignal.components(separatedBy: ": ").last.flatMap { Int($0.trimmingCharacters(in: .whitespaces)) }
        guard let name = number.flatMap(signalName) else { return terminatingSignal }
        return "\(name) (\(terminatingSignal))"
    }
}
