import Foundation
import Testing
@testable import LauncherCore

@Test func timeoutKillsGrandchildren() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let pidFile = folder.appendingPathComponent("pid")

    let result = try ShellCommand.run(
        "trap '' TERM; sleep 30 & echo $! > '\(pidFile.path)'; wait",
        environment: ["PATH": "/usr/bin:/bin"],
        timeout: 1
    )
    #expect(result.timedOut)

    let pid = try #require(pid_t(String(contentsOf: pidFile, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)))
    var alive = true
    for _ in 0..<50 {
        alive = kill(pid, 0) == 0
        if !alive { break }
        Thread.sleep(forTimeInterval: 0.1)
    }
    if alive { kill(pid, SIGKILL) }
    #expect(!alive)
}

private func onBackgroundQueue<T>(_ work: @escaping () throws -> T) throws -> T {
    var outcome: Result<T, Error>?
    let finished = DispatchSemaphore(value: 0)
    DispatchQueue.global().async {
        outcome = Result { try work() }
        finished.signal()
    }
    finished.wait()
    return try outcome!.get()
}

@Test func childStartsWithAnEmptySignalMaskFromABackgroundQueue() throws {
    let result = try onBackgroundQueue {
        try ShellCommand.run("ps -o sigmask= -p $$", environment: ["PATH": "/usr/bin:/bin"])
    }
    let mask = result.standardOutput.trimmingCharacters(in: .whitespacesAndNewlines)
    #expect(!mask.isEmpty && mask.allSatisfy { $0 == "0" })
}

@Test func timeoutStopsAChildFromABackgroundQueue() throws {
    let started = Date()
    let result = try onBackgroundQueue {
        try ShellCommand.run("sleep 30", environment: ["PATH": "/usr/bin:/bin"], timeout: 0.5)
    }
    #expect(result.timedOut)
    #expect(Date().timeIntervalSince(started) < 1)
}
