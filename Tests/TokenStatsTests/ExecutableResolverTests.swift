import XCTest
@testable import TokenStatsCore

@MainActor final class ExecutableResolverTests: XCTestCase {
    private let bundled = URL(fileURLWithPath: "/TokenStats.app/Contents/MacOS/ccusage")

    func testBundledAlwaysWins() async throws {
        for packaged in [true, false] {
            let resolver = CCUsageExecutableResolver(
                isExecutable: { _ in true }, shellProbe: { _ in XCTFail("Unexpected probe"); return nil },
                bundledExecutableURL: bundled, isAppBundle: packaged)
            let command = try await resolver.resolve()
            XCTAssertEqual(command, ResolvedCommand(executableURL: bundled, displayName: "ccusage", isBundled: true))
        }
    }

    func testMissingOrInvalidBundleNeverSearchesElsewhere() async throws {
        let root = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root.appending(path: "build/vendor/ccusage-20"),
                                                withIntermediateDirectories: true)
        for (url, packaged) in [(nil as URL?, true), (bundled, true), (bundled, false)] {
            let resolver = CCUsageExecutableResolver(currentDirectory: root, isExecutable: { path in
                XCTAssertEqual(path, url?.path)
                return path != url?.path
            }, shellProbe: { _ in XCTFail("Unexpected probe"); return nil },
               bundledExecutableURL: url, isAppBundle: packaged)
            do { _ = try await resolver.resolve(); XCTFail("Expected missing engine") }
            catch { XCTAssertEqual(error as? CCUsageError, .notInstalled) }
        }
    }

    func testDevelopmentPrefersNewestExecutableVendorThenStandardPaths() async throws {
        let root = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        for name in ["ccusage-9", "ccusage-10", "ccusage-11", "zzz"] {
            try FileManager.default.createDirectory(at: root.appending(path: "build/vendor/" + name),
                                                    withIntermediateDirectories: true)
        }
        let vendor = root.appending(path: "build/vendor/ccusage-10/ccusage")
        let paths = ["/opt/homebrew/bin/ccusage", "/usr/local/bin/ccusage", "/test/.bun/bin/ccusage",
                     "/test/.npm-global/bin/ccusage", "/test/.volta/bin/ccusage", "/test/.local/bin/ccusage",
                     "/test/.nix-profile/bin/ccusage"]
        let choices = [vendor.path, root.appending(path: "build/vendor/ccusage-9/ccusage").path] + paths
        for index in choices.indices {
            let valid = Set(choices[index...]).union([root.appending(path: "build/vendor/zzz/ccusage").path])
            let resolver = CCUsageExecutableResolver(home: URL(fileURLWithPath: "/test"), currentDirectory: root,
                isExecutable: { valid.contains($0) }, shellProbe: { _ in XCTFail("Unexpected probe"); return nil },
                bundledExecutableURL: nil, isAppBundle: false)
            let command = try await resolver.resolve()
            XCTAssertEqual(command.executableURL.path, choices[index])
            XCTAssertFalse(command.isBundled)
            XCTAssertEqual(command.displayName, "ccusage")
        }
    }

    func testNoPackageRunnerFallback() async {
        let resolver = CCUsageExecutableResolver(isExecutable: { path in
            XCTAssertTrue(path.hasSuffix("/ccusage"))
            return path.hasSuffix("/bunx") || path.hasSuffix("/npx")
        }, shellProbe: { name in
            XCTAssertEqual(name, "ccusage")
            return nil
        }, bundledExecutableURL: nil, isAppBundle: false)
        let status = await CCUsageCLIProvider(resolver: resolver).checkStatus()
        XCTAssertEqual(status, .missing)
    }

    func testVersionAndExecutablePermission() async throws {
        let dir = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = try script("test \"$1\" = --version && echo ccusage 20.1.3", in: dir)
        let resolver = CCUsageExecutableResolver(bundledExecutableURL: url, isAppBundle: true)
        let command = try await resolver.resolve()
        let version = try await resolver.probeVersion(command)
        XCTAssertEqual(version, "20.1.3")
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        do { _ = try await resolver.resolve(); XCTFail("Expected non-executable rejection") }
        catch { XCTAssertEqual(error as? CCUsageError, .notInstalled) }
    }

    func testVersionTimeout() async throws {
        let dir = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = try script("sleep 1; echo ccusage 20.1.3", in: dir)
        let resolver = CCUsageExecutableResolver(directVersionTimeout: 0.05, bundledExecutableURL: url)
        let command = try await resolver.resolve()
        do { _ = try await resolver.probeVersion(command); XCTFail("Expected timeout") }
        catch { XCTAssertEqual(error as? CCUsageError, .timeout) }
    }

    func testLoginProbeRunsOnce() async throws {
        actor Counter { var value = 0; func increment() { value += 1 } }
        let counter = Counter()
        let resolver = CCUsageExecutableResolver(isExecutable: { $0 == "/custom/ccusage" }, shellProbe: { name in
            XCTAssertEqual(name, "ccusage")
            await counter.increment()
            return "/custom/" + name
        }, bundledExecutableURL: nil, isAppBundle: false)
        async let first = resolver.resolve()
        async let second = resolver.resolve()
        let pair = try await (first, second)
        XCTAssertEqual(pair.0, pair.1)
        XCTAssertEqual(pair.0.executableURL.path, "/custom/ccusage")
        XCTAssertFalse(pair.0.isBundled)
        let calls = await counter.value
        XCTAssertEqual(calls, 1)
    }
}
