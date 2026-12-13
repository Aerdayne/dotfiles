import Foundation
import Testing
@testable import LauncherCore

private let environment = ["PATH": "/usr/bin:/bin"]

@Test func successReportsStatusZeroAndOutput() throws {
    let result = try ShellCommand.run("echo hello", environment: environment)
    #expect(result.status == 0)
    #expect(result.standardOutput == "hello\n")
    #expect(result.succeeded)
}

@Test func failureReportsStatusAndLastStderrLine() throws {
    let result = try ShellCommand.run("echo one >&2; echo two >&2; exit 2", environment: environment)
    #expect(result.status == 2)
    #expect(result.lastErrorLine == "two")
    #expect(!result.succeeded)
    #expect(result.failureMessage(label: "Move window") == "Move window failed. two")
}

@Test func failureWithoutStderrHasOnlyTheLabel() throws {
    let result = try ShellCommand.run("exit 1", environment: environment)
    #expect(result.failureMessage(label: "Sleep") == "Sleep failed.")
}

@Test func runsInTheGivenFolder() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let result = try ShellCommand.run("pwd -P", environment: environment, workingDirectory: folder)
    #expect(result.standardOutput.hasSuffix("/\(folder.lastPathComponent)\n"))
}

@Test func defaultFolderIsTheHomeFolder() throws {
    let result = try ShellCommand.run("pwd -P", environment: environment)
    #expect(result.standardOutput == "\(FileManager.default.homeDirectoryForCurrentUser.path)\n")
}

@Test func checkIsTrueOnlyForExitStatusZero() throws {
    #expect(try ShellCommand.isChecked("true", environment: environment))
    #expect(try !ShellCommand.isChecked("false", environment: environment))
}

@Test func slowCheckTimesOutAndCountsAsOff() throws {
    let started = Date()
    #expect(try !ShellCommand.isChecked("exec sleep 30", environment: environment, timeout: 0.3))
    #expect(Date().timeIntervalSince(started) < 5)
    let result = try ShellCommand.run("exec sleep 30", environment: environment, timeout: 0.3)
    #expect(result.timedOut)
    #expect(result.failureMessage(label: "Check") == "Check failed. It timed out.")
}

@Test func checkTimeoutIsTwoSeconds() {
    #expect(ShellCommand.checkTimeout == 2)
    #expect(Provider.timeout == 10)
}

@Test func resultKeepsAllOfStandardError() throws {
    let result = try ShellCommand.run("echo one >&2; echo two >&2", environment: environment)
    #expect(result.standardError == "one\ntwo\n")
}
