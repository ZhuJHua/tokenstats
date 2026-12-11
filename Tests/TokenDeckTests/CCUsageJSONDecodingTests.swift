import XCTest
@testable import TokenDeckCore

final class CCUsageJSONDecodingTests: XCTestCase {
    func testUnifiedAndSlices() throws {
        let report: CCUsageUnifiedReport = try decoded("unified_by_agent_breakdown")
        XCTAssertEqual([report.daily.count, report.weekly.count, report.monthly.count, report.session.count], [12, 3, 2, 12])
        let day = report.daily[0]
        XCTAssertEqual(day.agents.first?.agent, "antigravity")
        XCTAssertEqual(day.agents.first { $0.agent == "claude" }?.modelBreakdowns.first?.cacheCreation1hTokens, 828045)
        XCTAssertEqual(day.agents.first { $0.agent == "codex" }?.modelBreakdowns.first?.tierBreakdowns?.first?.tier, "fast")
        XCTAssertTrue(report.daily.flatMap(\.modelBreakdowns).contains { $0.missingPricing == true })
        XCTAssertEqual(report.totals.unpricedModels, ["deepseek-flash", "gemini-4-hydrogen-tiered-high"])
    }
    func testOmittedCosts() throws {
        let report: CCUsageUnifiedReport = try decoded("unified_no_cost")
        XCTAssertNil(report.totals.totalCost)
        XCTAssertNil(report.daily[0].agents[0].totalCost)
        XCTAssertNil(report.daily[0].modelBreakdowns[0].cost)
        let blocks: CCUsageBlocksReport = try decoded("blocks_no_cost")
        let active = try XCTUnwrap(blocks.blocks.first(where: \.isActive))
        XCTAssertNil(active.costUSD)
        XCTAssertNil(active.tokenLimitStatus)
        XCTAssertNil(active.projection?.totalCost)
        XCTAssertNotNil(active.burnRate?.costPerHour)
    }
    func testBlocksAndInstances() throws {
        let p = try fixturePayload()
        let blocks = try XCTUnwrap(p.blocks?.blocks)
        XCTAssertEqual(blocks.count, 10)
        XCTAssertEqual(blocks.last?.tokenLimitStatus?.status, .warning)
        let gap = try XCTUnwrap(blocks.first(where: \.isGap))
        XCTAssertNil(gap.actualEndTime)
        XCTAssertNil(gap.burnRate)
        XCTAssertNil(gap.projection)
        XCTAssertNil(gap.tokenLimitStatus)
        XCTAssertEqual(gap.costUSD, 0)
        XCTAssertEqual(p.instances?.projects.count, 3)
        XCTAssertEqual(p.instances?.projects["-Users-user-Developer-project-a"]?.first?.date, "2026-10-27")
    }
    func testFutureSchema() throws {
        let model = try JSONDecoder().decode(CCUsageModelBreakdown.self, from: Data(#"{"modelName":"x","inputTokens":1,"outputTokens":1,"cacheReadTokens":1,"cacheCreationTokens":1,"future":{},"estimatedPricing":true,"storedCost":0}"#.utf8))
        XCTAssertEqual(model.storedCost, 0)
        XCTAssertEqual(model.estimatedPricing, true)
        for (value, expected) in [("EXCEEDS", CCUsageLimitState.exceeds), ("NEW", .unknown("NEW"))] {
            let data = Data("{\"status\":\"\(value)\",\"limit\":5,\"projectedUsage\":6,\"percentUsed\":120}".utf8)
            XCTAssertEqual(try JSONDecoder().decode(CCUsageTokenLimitStatus.self, from: data).status, expected)
        }
        XCTAssertEqual(try JSONDecoder().decode(CCUsageBlocksReport.self, from: Data("{}".utf8)).blocks, [])
    }
}
