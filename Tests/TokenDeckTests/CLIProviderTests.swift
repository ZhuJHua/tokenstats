import XCTest
@testable import TokenDeckCore

@MainActor final class CLIProviderTests: XCTestCase {
    func testArguments() {
        for mode in CostMode.allCases {
            var options = UsageQueryOptions()
            options.costMode = mode
            options.timezoneIdentifier = "Asia/Shanghai"
            options.startOfWeek = "monday"
            options.sinceYYYYMMDD = "20261201"
            options.untilYYYYMMDD = "20261211"
            let common = ["--offline"] + (mode == .hide ? ["--no-cost"] : ["--mode", mode.rawValue]) + ["--timezone", "Asia/Shanghai", "--start-of-week", "monday", "--since", "20261201", "--until", "20261211"]
            XCTAssertEqual(CCUsageCLIProvider.arguments(for: .unified, options: options), ["daily", "--sections", "daily,weekly,monthly,session", "--by-agent", "--breakdown", "--json"] + common)
            XCTAssertEqual(CCUsageCLIProvider.arguments(for: .instances, options: options), ["claude", "daily", "--instances", "--json"] + common)
            options.offline = false
            let args = CCUsageCLIProvider.arguments(for: .unified, options: options)
            XCTAssertFalse(args.contains("--offline"))
        }
    }
    func testPartialRefreshRetainsCompatibleReportsAndWarnings() async throws {
        let prior = try fixturePayload()
        var incoming = prior
        incoming.instances = nil
        incoming.fetchedAt = fixedNow.addingTimeInterval(60)
        incoming.warnings = ["instances: invalid JSON"]
        let merged = incoming.retainingFailedReports(from: prior)
        var expected = incoming
        expected.instances = prior.instances
        XCTAssertEqual(merged, expected)
        let dir = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        try await SnapshotDiskCache(directory: dir).write(merged, generation: 1)
        let entry = await SnapshotDiskCache(directory: dir).load()
        XCTAssertEqual(entry?.payload, expected)
        incoming.options.costMode = .hide
        XCTAssertEqual(incoming.retainingFailedReports(from: prior), incoming)
        incoming.options = prior.options
        incoming.options.includeProjects = false
        XCTAssertNil(incoming.retainingFailedReports(from: prior).instances)
        incoming.warnings = []
        XCTAssertEqual(incoming.retainingFailedReports(from: prior), incoming)
    }
    func testEndToEndAndOptionalFailure() async throws {
        let dir = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        for name in ["unified_by_agent_breakdown", "claude_daily_instances"] {
            try FileManager.default.copyItem(at: fixtureURL(name), to: dir.appendingPathComponent(name))
        }
        let url = try script(#"""
        cd "$(dirname "$0")" || exit 1
        case "$1/$2" in
          --version/) echo 'ccusage 20.1.3' ;;
          daily/--sections) cat unified_by_agent_breakdown ;;
          claude/daily) cat claude_daily_instances ;;
          *) exit 2 ;;
        esac
        """#, in: dir)
        let provider = CCUsageCLIProvider(resolver: .init(bundledExecutableURL: url))
        _ = await provider.checkStatus()
        let first = try await provider.fetchRawPayload(options: .init())
        XCTAssertEqual(first.cliVersion, "20.1.3")
        XCTAssertEqual(first.instances?.projects.count, 3)
        XCTAssertEqual(first.warnings, [])
        try FileManager.default.removeItem(at: dir.appendingPathComponent("claude_daily_instances"))
        let partial = try await provider.fetchRawPayload(options: .init())
        XCTAssertEqual(partial.unified, first.unified)
        XCTAssertNil(partial.instances)
        XCTAssertEqual(partial.warnings.count, 1)
        var options = UsageQueryOptions()
        options.includeProjects = false
        let withoutProjects = try await provider.fetchRawPayload(options: options)
        XCTAssertEqual(withoutProjects.unified, first.unified)
        XCTAssertNil(withoutProjects.instances)
        XCTAssertEqual(withoutProjects.warnings, [])
        try Data("bad".utf8).write(to: dir.appendingPathComponent("unified_by_agent_breakdown"))
        do { _ = try await provider.fetchRawPayload(options: options); XCTFail() }
        catch CCUsageError.invalidJSON(let context) { XCTAssertTrue(context.hasPrefix("unified:")) }
    }
}
