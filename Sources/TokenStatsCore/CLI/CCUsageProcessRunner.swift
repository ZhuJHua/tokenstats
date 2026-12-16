import Foundation
import Darwin

// Cancellation may arrive on any executor. The worker owns all other process state.
private final class CancellationFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false
    func cancel() { lock.withLock { value = true } }
    var cancelled: Bool { lock.withLock { value } }
}

public struct CCUsageProcessRunner: Sendable {
    public var stdoutLimit = 64 * 1024 * 1024
    public var stderrLimit = 256 * 1024
    public var directTimeout: TimeInterval = 30
    public init() {}

    public func run(_ command: ResolvedCommand, arguments: [String], timeout: TimeInterval? = nil) async throws -> Data {
        let cancellation = CancellationFlag()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                DispatchQueue.global(qos: .utility).async {
                    continuation.resume(with: Result {
                        try execute(command, arguments, timeout ?? directTimeout, cancellation)
                    })
                }
            }
        } onCancel: { cancellation.cancel() }
    }

    private func execute(_ command: ResolvedCommand, _ arguments: [String], _ timeout: TimeInterval,
                         _ cancellation: CancellationFlag) throws -> Data {
        if cancellation.cancelled { throw CCUsageError.cancelled }
        var env = ProcessInfo.processInfo.environment
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let paths = ["/opt/homebrew/bin", "/usr/local/bin", "\(home)/.bun/bin", "\(home)/.volta/bin",
                     "\(home)/.npm-global/bin", "\(home)/.local/bin", command.executableURL.deletingLastPathComponent().path]
        env["PATH"] = (paths + [env["PATH"] ?? "/usr/bin:/bin"]).joined(separator: ":")
        env["LOG_LEVEL"] = "0"
        env["NO_COLOR"] = "1"
        env["FORCE_COLOR"] = "0"
        env["DO_NOT_TRACK"] = "1"
        let stdout = Pipe(), stderr = Pipe()
        let pipes = [stdout, stderr]
        var descriptors = pipes.map { pollfd(fd: $0.fileHandleForReading.fileDescriptor, events: Int16(POLLIN), revents: 0) }
        defer { for pipe in pipes { try? pipe.fileHandleForReading.close() } }
        let pid = try spawn(command, arguments: arguments, environment: env,
                            stdout: stdout.fileHandleForWriting.fileDescriptor,
                            stderr: stderr.fileHandleForWriting.fileDescriptor)
        for pipe in pipes { try? pipe.fileHandleForWriting.close() }
        defer {
            while waitpid(pid, nil, 0) == -1 && errno == EINTR {}
        }
        let caps = [stdoutLimit, stderrLimit]
        var chunks: [[Data]] = [[], []]
        var byteCounts = [0, 0]
        var chunk = [UInt8](repeating: 0, count: 64 * 1024)
        let deadline = ProcessInfo.processInfo.systemUptime + timeout
        var killAt: TimeInterval?, drainUntil: TimeInterval?, failure: CCUsageError?
        var exitStatus: Int32?
        // Observe exit without reaping until teardown is complete. The leader's PID
        // stays reserved even if a descendant outlives it and closes both pipes.
        while true {
            let now = ProcessInfo.processInfo.systemUptime
            if exitStatus == nil {
                var info = siginfo_t()
                if waitid(P_PID, id_t(pid), &info, WEXITED | WNOHANG | WNOWAIT) < 0 {
                    if errno == EINTR { continue }
                    throw CCUsageError.launchFailed(String(cString: strerror(errno)))
                }
                if info.si_pid == pid {
                    exitStatus = info.si_status
                    drainUntil = now + 1
                }
            }
            if cancellation.cancelled { failure = .cancelled }
            if failure == nil && exitStatus == nil && now >= deadline { failure = .timeout }
            if let killAt {
                if now >= killAt {
                    kill(-pid, SIGKILL)
                    break
                }
            } else if failure != nil || (drainUntil.map { now >= $0 } == true) {
                kill(-pid, SIGTERM)
                killAt = now + 1
            } else if exitStatus != nil && descriptors.allSatisfy({ $0.fd < 0 }) {
                break
            }
            // Service at most one chunk per pipe before checking deadlines again.
            guard poll(&descriptors, 2, 10) > 0 else { continue }
            for i in descriptors.indices where descriptors[i].revents != 0 {
                let count = read(descriptors[i].fd, &chunk, chunk.count)
                if count > 0 {
                    if count > caps[i] - byteCounts[i] { failure = failure ?? .outputLimitExceeded }
                    else if failure == nil {
                        chunks[i].append(Data(bytes: chunk, count: count))
                        byteCounts[i] += count
                    }
                } else if count == 0 || errno != EINTR { descriptors[i].fd = -1 }
            }
        }
        if let failure { throw failure }
        if let exitStatus, exitStatus != 0 {
            var diagnostic = Data(capacity: min(4096, byteCounts[1]))
            for part in chunks[1] {
                diagnostic.append(part.prefix(4096 - diagnostic.count))
                if diagnostic.count == 4096 { break }
            }
            let message = String(decoding: diagnostic, as: UTF8.self)
                .components(separatedBy: .controlCharacters).joined(separator: " ").trimmingCharacters(in: .whitespaces)
            throw CCUsageError.nonZeroExit(code: exitStatus, stderr: message)
        }
        if chunks[0].isEmpty { return Data() }
        if chunks[0].count == 1 { return chunks[0][0] }
        var output = Data(capacity: byteCounts[0])
        for part in chunks[0] { output.append(part) }
        return output
    }

    private func spawn(_ command: ResolvedCommand, arguments: [String], environment: [String: String],
                       stdout: Int32, stderr: Int32) throws -> pid_t {
        func check(_ code: Int32) throws {
            if code != 0 { throw CCUsageError.launchFailed(String(cString: strerror(code))) }
        }
        var actions: posix_spawn_file_actions_t?, attributes: posix_spawnattr_t?
        try check(posix_spawn_file_actions_init(&actions))
        defer { posix_spawn_file_actions_destroy(&actions) }
        try check(posix_spawnattr_init(&attributes))
        defer { posix_spawnattr_destroy(&attributes) }
        try check(posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_CLOEXEC_DEFAULT)))
        try check(posix_spawnattr_setpgroup(&attributes, 0))
        try check(posix_spawn_file_actions_addopen(&actions, STDIN_FILENO, "/dev/null", O_RDONLY, 0))
        try check(posix_spawn_file_actions_adddup2(&actions, stdout, STDOUT_FILENO))
        try check(posix_spawn_file_actions_adddup2(&actions, stderr, STDERR_FILENO))
        let executable = command.executableURL.path
        let argv = ([executable] + command.prefixArguments + arguments).map { strdup($0) }
        let envp = environment.map { strdup("\($0.key)=\($0.value)") }
        defer { argv.forEach { free($0) }; envp.forEach { free($0) } }
        guard !argv.contains(nil), !envp.contains(nil) else { throw CCUsageError.launchFailed("Out of memory") }
        var pid: pid_t = 0
        try check(posix_spawn(&pid, executable, &actions, &attributes, argv + [nil], envp + [nil]))
        return pid
    }
}
