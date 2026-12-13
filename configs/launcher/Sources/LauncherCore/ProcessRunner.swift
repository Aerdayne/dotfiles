import Foundation

struct ProcessResult {
    var status: Int32
    var standardOutput: Data
    var standardError: Data
    var timedOut: Bool

    var lastErrorLine: String? {
        String(decoding: standardError, as: UTF8.self)
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .last { !$0.isEmpty }
    }
}

enum ProcessRunner {
    static func run(
        executable: URL,
        arguments: [String],
        environment: [String: String]?,
        workingDirectory: URL,
        timeout: TimeInterval?
    ) throws -> ProcessResult {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("launcher-process-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let outputURL = directory.appendingPathComponent("stdout")
        let errorURL = directory.appendingPathComponent("stderr")
        FileManager.default.createFile(atPath: outputURL.path, contents: nil)
        FileManager.default.createFile(atPath: errorURL.path, contents: nil)
        let outputHandle = try FileHandle(forWritingTo: outputURL)
        let errorHandle = try FileHandle(forWritingTo: errorURL)
        defer {
            try? outputHandle.close()
            try? errorHandle.close()
        }

        func check(_ code: Int32) throws {
            if code != 0 { throw NSError(domain: NSPOSIXErrorDomain, code: Int(code)) }
        }

        var fileActions: posix_spawn_file_actions_t?
        try check(posix_spawn_file_actions_init(&fileActions))
        defer { posix_spawn_file_actions_destroy(&fileActions) }
        try check(posix_spawn_file_actions_addopen(&fileActions, 0, "/dev/null", O_RDONLY, 0))
        try check(posix_spawn_file_actions_adddup2(&fileActions, outputHandle.fileDescriptor, 1))
        try check(posix_spawn_file_actions_adddup2(&fileActions, errorHandle.fileDescriptor, 2))
        try check(posix_spawn_file_actions_addchdir_np(&fileActions, workingDirectory.path))

        var emptyMask = sigset_t()
        sigemptyset(&emptyMask)
        var allSignals = sigset_t()
        sigfillset(&allSignals)
        var attributes: posix_spawnattr_t?
        try check(posix_spawnattr_init(&attributes))
        defer { posix_spawnattr_destroy(&attributes) }
        try check(posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_SETSIGMASK | POSIX_SPAWN_SETSIGDEF | POSIX_SPAWN_CLOEXEC_DEFAULT)))
        try check(posix_spawnattr_setpgroup(&attributes, 0))
        try check(posix_spawnattr_setsigmask(&attributes, &emptyMask))
        try check(posix_spawnattr_setsigdefault(&attributes, &allSignals))

        let argumentStrings = ([executable.path] + arguments).map { strdup($0) } + [nil]
        let environmentStrings = (environment ?? ProcessInfo.processInfo.environment).map { strdup("\($0.key)=\($0.value)") } + [nil]
        defer {
            argumentStrings.forEach { free($0) }
            environmentStrings.forEach { free($0) }
        }
        var pid: pid_t = 0
        try check(posix_spawn(&pid, executable.path, &fileActions, &attributes, argumentStrings, environmentStrings))

        let finished = DispatchSemaphore(value: 0)
        var waitStatus: Int32 = 0
        var waitError: Int32 = 0
        Thread.detachNewThread {
            while waitpid(pid, &waitStatus, 0) == -1 {
                if errno != EINTR {
                    waitError = errno
                    break
                }
            }
            finished.signal()
        }

        var timedOut = false
        if let timeout, finished.wait(timeout: .now() + timeout) == .timedOut {
            timedOut = true
            killpg(pid, SIGTERM)
            if finished.wait(timeout: .now() + 1) == .timedOut {
                killpg(pid, SIGKILL)
                finished.wait()
            }
            killpg(pid, SIGKILL)
        } else if timeout == nil {
            finished.wait()
        }
        try check(waitError)
        let status = waitStatus & 0x7f == 0 ? (waitStatus >> 8) & 0xff : waitStatus & 0x7f

        return ProcessResult(
            status: status,
            standardOutput: try Data(contentsOf: outputURL),
            standardError: try Data(contentsOf: errorURL),
            timedOut: timedOut
        )
    }
}
