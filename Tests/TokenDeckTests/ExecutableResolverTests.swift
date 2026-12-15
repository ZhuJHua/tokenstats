import XCTest
@testable import TokenDeckCore

@MainActor final class ExecutableResolverTests: XCTestCase {
    func testBundledDefaultAndExplicitAutoDetection() async throws {
        let url = URL(fileURLWithPath: "/TokenDeck.app/Contents/MacOS/ccusage")
        let resolver = CCUsageExecutableResolver(
            isExecutable: { $0 == url.path || $0 == "/usr/local/bin/ccusage" },
            shellProbe: { _ in nil }, bundledExecutableURL: url)
        let builtIn = try await resolver.resolve()
        XCTAssertEqual(builtIn, ResolvedCommand(executableURL: url, displayName: "ccusage", isBundled: true))
        let system = try await resolver.resolve(.autoDetect)
        XCTAssertFalse(system.isBundled)
        XCTAssertEqual(system.executableURL.path, "/usr/local/bin/ccusage")
    }

    func testUnbundledFallback() async throws {
        let system = CCUsageExecutableResolver(isExecutable: { $0 == "/usr/local/bin/ccusage" },
                                               shellProbe: { _ in nil }, bundledExecutableURL: nil)
        let direct = try await system.resolve(.bundled)
        XCTAssertEqual(direct.executableURL.path, "/usr/local/bin/ccusage")
        XCTAssertFalse(direct.isBundled)
        let runners = CCUsageExecutableResolver(isExecutable: { $0 == "/opt/homebrew/bin/bunx" },
                                                shellProbe: { _ in nil }, bundledExecutableURL: nil)
        do { _ = try await runners.resolve(); XCTFail() }
        catch { XCTAssertEqual(error as? CCUsageError, .notInstalled) }
        let bun = try await runners.resolve(allowPackageRunners: true)
        XCTAssertFalse(bun.isBundled)
        XCTAssertTrue(bun.isPackageRunner)
        XCTAssertEqual(bun.prefixArguments, ["ccusage"])
    }

    func testPrioritiesAndPrefixArguments() async throws {
        func resolver(_ paths: Set<String>) -> CCUsageExecutableResolver {
            .init(home: URL(fileURLWithPath: "/test"), isExecutable: { paths.contains($0) }, shellProbe: { _ in nil })
        }
        let direct = resolver(["/usr/local/bin/ccusage", "/opt/homebrew/bin/ccusage", "/test/.bun/bin/bunx"])
        let command = try await direct.resolve(.autoDetect, allowPackageRunners: true)
        XCTAssertEqual(command.executableURL.path, "/opt/homebrew/bin/ccusage")
        XCTAssertEqual(command.prefixArguments, [])
        let fallback = resolver(["/test/.bun/bin/bunx", "/usr/local/bin/npx"])
        let bun = try await fallback.resolve(.autoDetect, allowPackageRunners: true)
        let npx = try await fallback.resolve(.npx)
        XCTAssertEqual(bun.prefixArguments, ["ccusage"])
        XCTAssertTrue(bun.isPackageRunner)
        XCTAssertEqual(npx.prefixArguments, ["-y", "ccusage"])
        let missing = await CCUsageCLIProvider(resolver: fallback).checkStatus()
        XCTAssertEqual(missing, .missing)
    }
    func testCustomAndVersion() async throws {
        let dir = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let resolver = CCUsageExecutableResolver()
        let url = try script("echo ccusage 20.1.3", in: dir)
        let command = try await resolver.resolve(.customPath(url.path))
        let version = try await resolver.probeVersion(command)
        XCTAssertEqual(version, "20.1.3")
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        for path in [url.path, dir.appendingPathComponent("missing").path, dir.path] {
            do { _ = try await resolver.resolve(.customPath(path)); XCTFail() }
            catch { XCTAssertEqual(error as? CCUsageError, .notInstalled) }
        }
    }
    func testPackageVersionProbeAllowsColdStart() async throws {
        let dir = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = try script("sleep 0.2; echo ccusage 20.1.3", in: dir)
        var runner = CCUsageProcessRunner()
        runner.packageTimeout = 1.5
        let resolver = CCUsageExecutableResolver(directVersionTimeout: 0.05, versionRunner: runner)
        let direct = ResolvedCommand(executableURL: url, displayName: "ccusage")
        do { _ = try await resolver.probeVersion(direct); XCTFail("Expected direct timeout") }
        catch { XCTAssertEqual(error as? CCUsageError, .timeout) }
        let package = ResolvedCommand(executableURL: url, displayName: "bunx ccusage", isPackageRunner: true)
        let version = try await resolver.probeVersion(package)
        XCTAssertEqual(version, "20.1.3")
    }
    func testLoginProbeRunsOnce() async throws {
        actor Counter { var value = 0; func increment() { value += 1 } }
        let counter = Counter()
        let resolver = CCUsageExecutableResolver(isExecutable: { $0 == "/custom/ccusage" }, shellProbe: { name in
            await counter.increment()
            return "/custom/" + name
        })
        async let first = resolver.resolve()
        async let second = resolver.resolve()
        let pair = try await (first, second)
        XCTAssertEqual(pair.0, pair.1)
        let calls = await counter.value
        XCTAssertEqual(calls, 1)
    }
}
