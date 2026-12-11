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
    public var packageTimeout: TimeInterval = 60
    public init() {}

    public func run(_ command: ResolvedCommand, arguments: [String], timeout: TimeInterval? = nil) async throws -> Data {
        let cancellation = CancellationFlag()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                DispatchQueue.global(qos: .utility).async {
                    continuation.resume(with: Result {
                        try execute(command, arguments, timeout ?? (command.isPackageRunner ? packageTimeout : directTimeout), cancellation)
                    })
                }
            }
        } onCancel: { cancellation.cancel() }
    }

    private func execute(_ command: ResolvedCommand, _ arguments: [String], _ timeout: TimeInterval,
                         _ cancellation: CancellationFlag) throws -> Data {
        if cancellation.cancelled { throw CCUsageError.cancelled }
        let process = Process()
        process.executableURL = command.executableURL
        process.arguments = command.prefixArguments + arguments
        var env = ProcessInfo.processInfo.environment
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let paths = ["/opt/homebrew/bin", "/usr/local/bin", "\(home)/.bun/bin", "\(home)/.volta/bin",
                     "\(home)/.npm-global/bin", "\(home)/.local/bin", command.executableURL.deletingLastPathComponent().path]
        env["PATH"] = (paths + [env["PATH"] ?? "/usr/bin:/bin"]).joined(separator: ":")
        env["LOG_LEVEL"] = "0"
        env["NO_COLOR"] = "1"
        env["FORCE_COLOR"] = "0"
        process.environment = env
        let stdout = Pipe(), stderr = Pipe()
        process.standardOutput = stdout
        process.standardError = stderr
        let pipes = [stdout, stderr]
        var descriptors = pipes.map { pollfd(fd: $0.fileHandleForReading.fileDescriptor, events: Int16(POLLIN), revents: 0) }
        defer { for pipe in pipes { try? pipe.fileHandleForReading.close() } }
        do { try process.run() } catch { throw CCUsageError.launchFailed(error.localizedDescription) }
        let caps = [stdoutLimit, stderrLimit]
        var buffers = [Data(), Data()]
        var chunk = [UInt8](repeating: 0, count: 64 * 1024)
        let deadline = ProcessInfo.processInfo.systemUptime + timeout
        var killAt: TimeInterval?, drainUntil: TimeInterval?, failure: CCUsageError?
        // Multiplex both descriptors. Each ready pipe gets at most one chunk per turn,
        // so a flooded stream cannot starve the other stream or the lifecycle checks.
        while true {
            let now = ProcessInfo.processInfo.systemUptime
            let running = process.isRunning
            if cancellation.cancelled { failure = .cancelled }
            if failure == nil && running && now >= deadline { failure = .timeout }
            if running, failure != nil {
                if killAt == nil {
                    kill(process.processIdentifier, SIGTERM)
                    killAt = now + 1
                } else if now >= killAt! { kill(process.processIdentifier, SIGKILL) }
            }
            if !running {
                drainUntil = drainUntil ?? now + 1
                if descriptors.allSatisfy({ $0.fd < 0 }) || now >= drainUntil! || failure != nil { break }
            }
            guard poll(&descriptors, 2, 10) > 0 else { continue }
            for i in descriptors.indices where descriptors[i].revents != 0 {
                let count = read(descriptors[i].fd, &chunk, chunk.count)
                if count > 0 {
                    if count > caps[i] - buffers[i].count { failure = failure ?? .outputLimitExceeded }
                    else if failure == nil { buffers[i].append(chunk, count: count) }
                } else if count == 0 || errno != EINTR { descriptors[i].fd = -1 }
            }
        }
        if let failure { throw failure }
        if process.terminationStatus != 0 {
            let message = String(decoding: buffers[1].prefix(4096), as: UTF8.self)
                .components(separatedBy: .controlCharacters).joined(separator: " ").trimmingCharacters(in: .whitespaces)
            throw CCUsageError.nonZeroExit(code: process.terminationStatus, stderr: message)
        }
        return buffers[0]
    }
}
