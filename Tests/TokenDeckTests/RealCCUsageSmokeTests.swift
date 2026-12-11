import Foundation
import XCTest
@testable import TokenDeckCore

/// Opt-in smoke test against the real local `ccusage` CLI.
/// Skipped unless `TOKENDECK_REAL_SMOKE=1` is set, so CI never needs ccusage or network.
///
///     TOKENDECK_REAL_SMOKE=1 swift test --filter RealCCUsageSmokeTests
///
/// Optional: `TOKENDECK_SMOKE_MODE=auto|bunx|npx` (default `auto` with package-runner fallback).
final class RealCCUsageSmokeTests: XCTestCase {
    private func skipUnlessEnabled() throws {
        let env = ProcessInfo.processInfo.environment
        try XCTSkipUnless(env["TOKENDECK_REAL_SMOKE"] == "1", "Set TOKENDECK_REAL_SMOKE=1 to run against local ccusage")
    }

    private var mode: CCUsageExecutableMode {
        switch ProcessInfo.processInfo.environment["TOKENDECK_SMOKE_MODE"] {
        case "bunx": .bunx
        case "npx": .npx
        default: .autoDetect
        }
    }

    func testRealPayloadDecodesAndProjectsInAllCostModes() async throws {
        try skipUnlessEnabled()
        let provider = CCUsageCLIProvider(mode: mode, allowPackageRunners: true)
        let status = await provider.checkStatus()
        print("[smoke] status: \(status)")
        for costMode in CostMode.allCases {
            var options = UsageQueryOptions()
            options.costMode = costMode
            let started = Date()
            let payload = try await provider.fetchRawPayload(options: options)
            let fetchMs = Date().timeIntervalSince(started) * 1000
            XCTAssertFalse(payload.unified.daily.isEmpty, "expected real daily rows")
            XCTAssertNotNil(payload.blocks, "blocks query failed: \(payload.warnings)")
            XCTAssertNotNil(payload.instances, "instances query failed: \(payload.warnings)")
            if costMode == .hide { XCTAssertNil(payload.unified.totals.totalCost) }

            let projStart = Date()
            var filter = DashboardFilter()
            filter.costMode = costMode
            var snapshot = DashboardProjector.project(payload: payload, filter: filter, now: Date())
            for range in [TimeRange.today, .last30d, .thisMonth, .allTime] {
                filter.timeRange = range
                snapshot = DashboardProjector.project(payload: payload, filter: filter, now: Date())
            }
            let projMs = Date().timeIntervalSince(projStart) * 1000 / 5
            print("""
            [smoke] mode=\(costMode.rawValue) fetch=\(Int(fetchMs))ms avgProjection=\(String(format: "%.2f", projMs))ms \
            daily=\(payload.unified.daily.count) weekly=\(payload.unified.weekly.count) monthly=\(payload.unified.monthly.count) \
            sessions=\(payload.unified.session.count) blocks=\(payload.blocks?.blocks.count ?? -1) \
            projects=\(payload.instances?.projects.count ?? -1) agents=\(snapshot.availableAgents.map(\.id)) \
            allTimeTokens=\(snapshot.totals.totalTokens) cost=\(snapshot.totals.cost.map { String(format: "%.2f", $0) } ?? "hidden") \
            activeBlock=\(snapshot.activeBlock.map { "\($0.status.map { "\($0)" } ?? "nil") \(Int($0.currentPercentOfLimit ?? 0))%" } ?? "none") \
            warnings=\(payload.warnings)
            """)
        }
    }
}
