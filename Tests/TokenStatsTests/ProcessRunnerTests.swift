import XCTest
import Darwin
@testable import TokenStatsCore

@MainActor final class ProcessRunnerTests: XCTestCase {
    private let shell = ResolvedCommand(executableURL: URL(fileURLWithPath: "/bin/sh"), prefixArguments: ["-c"], displayName: "sh")
    func testConcurrentLargeOutput() async throws {
        for count in [300_000, 5_242_880] {
            let data = try await CCUsageProcessRunner().run(shell, arguments: ["head -c 200000 /dev/zero >&2 & head -c \(count) /dev/zero; wait"])
            XCTAssertEqual(data.count, count)
        }
    }
    func testOutputCaps() async {
        var runner = CCUsageProcessRunner()
        runner.stdoutLimit = 8000
        for redirect in ["", " >&2"] {
            do { _ = try await runner.run(shell, arguments: ["exec yes" + redirect]); XCTFail("Expected output cap") }
            catch { XCTAssertEqual(error as? CCUsageError, .outputLimitExceeded) }
        }
    }
    func testExitAndEnvironment() async throws {
        let data = try await CCUsageProcessRunner().run(shell, arguments: [#"echo "$LOG_LEVEL/$NO_COLOR/$FORCE_COLOR/$DO_NOT_TRACK/$PATH""#])
        XCTAssertTrue(String(decoding: data, as: UTF8.self).hasPrefix("0/1/0/1//opt/homebrew/bin:/usr/local/bin:"))
        do { _ = try await CCUsageProcessRunner().run(shell, arguments: ["echo 'node missing' >&2; exit 127"]); XCTFail() }
        catch { XCTAssertEqual(error as? CCUsageError, .nonZeroExit(code: 127, stderr: "node missing")) }
    }
    // The worker ignores TERM and closes the report pipes. Cleanup must continue
    // even when the shell leader has exited and both reads have reached EOF.
    private let startWorker = #"trap '' TERM; sleep 30 >/dev/null 2>&1 & echo $! > "$1"; trap - TERM; "#

    private func assertGone(_ pid: Int32, file: StaticString = #filePath, line: UInt = #line) async throws {
        for _ in 0..<100 {
            if kill(pid, 0) == -1 && errno == ESRCH { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        kill(pid, SIGKILL)
        XCTFail("Process \(pid) survived teardown", file: file, line: line)
    }

    private func pid(in url: URL) throws -> Int32 {
        try XCTUnwrap(Int32(String(contentsOf: url, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)))
    }

    func testTimeoutEscalates() async throws {
        let dir = try temporaryDirectory(), file = dir.appendingPathComponent("worker")
        defer { try? FileManager.default.removeItem(at: dir) }
        let start = Date()
        do { _ = try await CCUsageProcessRunner().run(shell, arguments: [startWorker + "wait", "sh", file.path], timeout: 0.2); XCTFail() }
        catch { XCTAssertEqual(error as? CCUsageError, .timeout) }
        XCTAssertLessThan(Date().timeIntervalSince(start), 2.5)
        try await assertGone(pid(in: file))
    }
    func testCancellationReapsChildAndWorker() async throws {
        let dir = try temporaryDirectory(), file = dir.appendingPathComponent("worker"), leader = dir.appendingPathComponent("leader")
        defer { try? FileManager.default.removeItem(at: dir) }
        let task = Task { try await CCUsageProcessRunner().run(shell, arguments: [#"echo $$ > "$2"; "# + startWorker + "wait", "sh", file.path, leader.path]) }
        for _ in 0..<100 where !FileManager.default.fileExists(atPath: file.path) { try await Task.sleep(for: .milliseconds(10)) }
        task.cancel()
        do { _ = try await task.value; XCTFail() } catch { XCTAssertEqual(error as? CCUsageError, .cancelled) }
        try await assertGone(pid(in: leader))
        try await assertGone(pid(in: file))
    }
    func testCapKillsWorker() async throws {
        let dir = try temporaryDirectory(), file = dir.appendingPathComponent("worker")
        defer { try? FileManager.default.removeItem(at: dir) }
        var runner = CCUsageProcessRunner(); runner.stdoutLimit = 100
        do { _ = try await runner.run(shell, arguments: [startWorker + "exec yes", "sh", file.path]); XCTFail() }
        catch { XCTAssertEqual(error as? CCUsageError, .outputLimitExceeded) }
        try await assertGone(pid(in: file))
    }
    func testDescendantHoldingPipe() async throws {
        let start = Date()
        let data = try await CCUsageProcessRunner().run(shell, arguments: ["trap '' TERM; sleep 30 & echo $!; echo hi"])
        let lines = String(decoding: data, as: UTF8.self).split(separator: "\n")
        XCTAssertEqual(lines.last, "hi")
        try await assertGone(XCTUnwrap(lines.first.flatMap { Int32($0) }))
        XCTAssertLessThan(Date().timeIntervalSince(start), 2.75)
    }
}

extension ProcessRunnerTests {
    func testExactCapsAndTruncatedDiagnostic() async throws {
        var runner = CCUsageProcessRunner()
        runner.stdoutLimit = 131_072
        runner.stderrLimit = 8192
        let data = try await runner.run(shell, arguments: ["head -c 131072 /dev/zero; head -c 8192 /dev/zero >&2"])
        XCTAssertEqual(data, Data(count: runner.stdoutLimit))
        do {
            _ = try await runner.run(shell, arguments: ["printf 'start' >&2; printf '%08187d' 0 >&2; exit 3"])
            XCTFail("Expected nonzero exit")
        } catch {
            XCTAssertEqual(error as? CCUsageError, .nonZeroExit(code: 3, stderr: "start" + String(repeating: "0", count: 4091)))
        }
    }
}
