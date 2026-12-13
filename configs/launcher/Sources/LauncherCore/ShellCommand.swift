import Foundation

public struct ShellResult: Equatable {
    public var status: Int32
    public var standardOutput: String
    public var standardError: String
    public var lastErrorLine: String?
    public var timedOut: Bool

    public var succeeded: Bool { status == 0 && !timedOut }

    public func failureMessage(label: String) -> String {
        let reason = timedOut ? "It timed out." : lastErrorLine
        guard let reason else { return "\(label) failed." }
        return "\(label) failed. \(reason)"
    }
}

public enum ShellCommand {
    public static let checkTimeout: TimeInterval = 2

    public static func run(
        _ command: String,
        environment: [String: String]? = nil,
        workingDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        timeout: TimeInterval? = nil
    ) throws -> ShellResult {
        let result = try ProcessRunner.run(
            executable: URL(fileURLWithPath: "/bin/sh"),
            arguments: ["-c", command],
            environment: environment,
            workingDirectory: workingDirectory,
            timeout: timeout
        )
        return ShellResult(
            status: result.status,
            standardOutput: String(decoding: result.standardOutput, as: UTF8.self),
            standardError: String(decoding: result.standardError, as: UTF8.self),
            lastErrorLine: result.lastErrorLine,
            timedOut: result.timedOut
        )
    }

    public static func isChecked(
        _ command: String,
        environment: [String: String]? = nil,
        workingDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        timeout: TimeInterval = checkTimeout
    ) throws -> Bool {
        try run(command, environment: environment, workingDirectory: workingDirectory, timeout: timeout).succeeded
    }
}
