import XCTest
import Darwin
@testable import TokenDeckCore

@MainActor final class ProcessRunnerTests: XCTestCase {
    private let shell = ResolvedCommand(executableURL: URL(fileURLWithPath: "/bin/sh"), prefixArguments: ["-c"], displayName: "sh", isPackageRunner: false)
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
        let data = try await CCUsageProcessRunner().run(shell, arguments: [#"echo "$LOG_LEVEL/$NO_COLOR/$FORCE_COLOR/$PATH""#])
        XCTAssertTrue(String(decoding: data, as: UTF8.self).hasPrefix("0/1/0//opt/homebrew/bin:/usr/local/bin:"))
        do { _ = try await CCUsageProcessRunner().run(shell, arguments: ["echo 'node missing' >&2; exit 127"]); XCTFail() }
        catch { XCTAssertEqual(error as? CCUsageError, .nonZeroExit(code: 127, stderr: "node missing")) }
    }
    func testTimeoutEscalates() async {
        let start = Date()
        do { _ = try await CCUsageProcessRunner().run(shell, arguments: ["trap '' TERM; exec sleep 30"], timeout: 0.1); XCTFail() }
        catch { XCTAssertEqual(error as? CCUsageError, .timeout) }
        XCTAssertLessThan(Date().timeIntervalSince(start), 2.5)
    }
    func testCancellationReapsChild() async throws {
        let dir = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let pidFile = dir.appendingPathComponent("pid")
        let task = Task { try await CCUsageProcessRunner().run(shell, arguments: [#"echo $$ > "$1"; exec sleep 30"#, "sh", pidFile.path]) }
        for _ in 0..<100 where !FileManager.default.fileExists(atPath: pidFile.path) { try await Task.sleep(for: .milliseconds(10)) }
        let pid = try XCTUnwrap(Int32(String(contentsOf: pidFile, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)))
        let start = Date()
        task.cancel()
        do { _ = try await task.value; XCTFail() } catch { XCTAssertEqual(error as? CCUsageError, .cancelled) }
        XCTAssertLessThan(Date().timeIntervalSince(start), 2)
        XCTAssertEqual(kill(pid, 0), -1)
    }
    func testDescendantHoldingPipe() async throws {
        let start = Date()
        let data = try await CCUsageProcessRunner().run(shell, arguments: ["sleep 30 & echo $!; echo hi"])
        let lines = String(decoding: data, as: UTF8.self).split(separator: "\n")
        if let pid = lines.first.flatMap({ Int32($0) }) { kill(pid, SIGTERM) }
        XCTAssertEqual(lines.last, "hi")
        XCTAssertLessThan(Date().timeIntervalSince(start), 2.1)
    }
}
