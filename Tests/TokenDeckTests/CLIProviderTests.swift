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
            XCTAssertEqual(CCUsageCLIProvider.arguments(for: .blocks, options: options), ["claude", "blocks", "--json"] + common + ["--token-limit", "max"])
            options.tokenLimit = .fixed(500)
            options.offline = false
            let args = CCUsageCLIProvider.arguments(for: .blocks, options: options)
            XCTAssertFalse(args.contains("--offline"))
            XCTAssertEqual(args.last, "500")
        }
    }
    func testPartialRefreshRetainsCompatibleReportsAndWarnings() async throws {
        let prior = try fixturePayload()
        var incoming = prior
        incoming.blocks = nil
        incoming.instances = nil
        incoming.fetchedAt = fixedNow.addingTimeInterval(60)
        incoming.warnings = ["blocks: timeout", "instances: invalid JSON"]
        let merged = incoming.retainingFailedReports(from: prior)
        var expected = incoming
        expected.blocks = prior.blocks
        expected.instances = prior.instances
        XCTAssertEqual(merged, expected)
        let dir = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        try await SnapshotDiskCache(directory: dir).write(merged, generation: 1)
        let entry = await SnapshotDiskCache(directory: dir).load()
        XCTAssertEqual(entry?.payload, expected)
        incoming.options.tokenLimit = .fixed(500)
        XCTAssertNil(incoming.retainingFailedReports(from: prior).blocks)
        XCTAssertEqual(incoming.retainingFailedReports(from: prior).instances, prior.instances)
        incoming.options.costMode = .hide
        XCTAssertEqual(incoming.retainingFailedReports(from: prior), incoming)
        incoming.options = prior.options
        incoming.options.includeProjects = false
        XCTAssertNil(incoming.retainingFailedReports(from: prior).instances)
        incoming.warnings = []
        XCTAssertEqual(incoming.retainingFailedReports(from: prior), incoming)
        incoming.blocks = prior.blocks
        incoming.blocks?.blocks = []
        XCTAssertEqual(incoming.retainingFailedReports(from: prior).blocks?.blocks.count, 0)
    }
    func testEndToEndAndOptionalFailure() async throws {
        let dir = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        for name in ["unified_by_agent_breakdown", "blocks_token_limit_max", "claude_daily_instances"] {
            try FileManager.default.copyItem(at: fixtureURL(name), to: dir.appendingPathComponent(name))
        }
        let url = try script(#"""
        cd "$(dirname "$0")" || exit 1
        case "$1/$2" in
          --version/) echo 'ccusage 20.1.3' ;;
          daily/--sections) cat unified_by_agent_breakdown ;;
          claude/blocks) cat blocks_token_limit_max ;;
          claude/daily) cat claude_daily_instances ;;
          *) exit 2 ;;
        esac
        """#, in: dir)
        let provider = CCUsageCLIProvider(mode: .customPath(url.path))
        _ = await provider.checkStatus()
        let first = try await provider.fetchRawPayload(options: .init())
        XCTAssertEqual(first.cliVersion, "20.1.3")
        XCTAssertEqual(first.blocks?.blocks.count, 10)
        XCTAssertEqual(first.instances?.projects.count, 3)
        XCTAssertEqual(first.warnings, [])
        try FileManager.default.removeItem(at: dir.appendingPathComponent("blocks_token_limit_max"))
        var options = UsageQueryOptions()
        options.includeProjects = false
        let partial = try await provider.fetchRawPayload(options: options)
        XCTAssertEqual(partial.unified, first.unified)
        XCTAssertNil(partial.blocks)
        XCTAssertNil(partial.instances)
        XCTAssertEqual(partial.warnings.count, 1)
        try Data("bad".utf8).write(to: dir.appendingPathComponent("unified_by_agent_breakdown"))
        do { _ = try await provider.fetchRawPayload(options: options); XCTFail() }
        catch CCUsageError.invalidJSON(let context) { XCTAssertTrue(context.hasPrefix("unified:")) }
    }
}
