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
    }
    func testInstances() throws {
        let p = try fixturePayload()
        XCTAssertEqual(p.instances?.projects.count, 3)
        XCTAssertEqual(p.instances?.projects["-Users-user-Developer-project-a"]?.first?.date, "2026-10-27")
    }
    func testFutureSchema() throws {
        let model = try JSONDecoder().decode(CCUsageModelBreakdown.self, from: Data(#"{"modelName":"x","inputTokens":1,"outputTokens":1,"cacheReadTokens":1,"cacheCreationTokens":1,"future":{},"estimatedPricing":true,"storedCost":0}"#.utf8))
        XCTAssertEqual(model.storedCost, 0)
        XCTAssertEqual(model.estimatedPricing, true)
    }
    func testMenuBarLabelStyleLegacyFallbackDecoding() throws {
        func decodeStyle(_ raw: String) throws -> MenuBarLabelStyle {
            try JSONDecoder().decode(MenuBarLabelStyle.self, from: Data("\"\(raw)\"".utf8))
        }
        XCTAssertEqual(try decodeStyle("Today Cost"), .todayCost)
        XCTAssertEqual(try decodeStyle("todayCost"), .todayCost)
        XCTAssertEqual(try decodeStyle("Icon Only"), .iconOnly)
        XCTAssertEqual(try decodeStyle("iconOnly"), .iconOnly)
        XCTAssertEqual(try decodeStyle("icon"), .iconOnly)
        for legacy in ["blockPercent", "5h Block %", "Cost & block", "block", "both", "unknownLegacy"] {
            XCTAssertEqual(try decodeStyle(legacy), .todayCost, "Expected legacy \(legacy) to decode as .todayCost")
        }
    }
}
