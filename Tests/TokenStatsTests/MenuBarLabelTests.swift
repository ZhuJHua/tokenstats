import XCTest
@testable import TokenStatsCore

final class MenuBarLabelTests: XCTestCase {
    private let locale = Locale(identifier: "en")
    private let styles = MenuBarLabelStyle.allCases

    private func labels(_ snapshot: DashboardSnapshot?, visible: Bool = true) -> [String] {
        styles.map { MenuBarLabelFormatter.format(style: $0, snapshot: snapshot, costVisible: visible, locale: locale) }
    }

    private func snapshot(cost: Double?, missing: Bool = false, active: Bool = true,
                          mode: CostMode = .auto) throws -> DashboardSnapshot {
        var payload = try fixturePayload()
        var day = try XCTUnwrap(payload.unified.daily.last)
        var model = try XCTUnwrap(day.modelBreakdowns.first)
        model.missingPricing = missing
        model.storedCost = nil
        model.cost = cost
        day.modelBreakdowns = [model]
        day.totalCost = cost
        day.inputTokens = 1_240_000
        day.cacheReadTokens = 38_760_000
        day.cacheCreationTokens = 0
        day.outputTokens = 2_300_000
        day.totalTokens = 42_300_000
        payload.unified.daily = active ? [day] : []
        var filter = DashboardFilter()
        filter.costMode = mode
        return DashboardProjector.project(payload: payload, filter: filter, now: fixedNow,
                                          calendar: DashboardProjector.calendar(timeZone: TimeZone(secondsFromGMT: 0)!))
    }

    func testPricedAndHiddenStyles() throws {
        let priced = try snapshot(cost: 70.74)
        XCTAssertEqual(styles, [.iconOnly, .todayCost, .todayTokens, .cacheHit, .costAndTokens, .tokensAndCache, .costAndCache])
        let expected = ["", "$70.74", "42.3M", "96.9%", "$70.74 · 42.3M", "42.3M · 96.9%", "$70.74 · 96.9%"]
        XCTAssertEqual(labels(priced), expected)
        let hidden = ["", "42.3M", "42.3M", "96.9%", "42.3M", "42.3M · 96.9%", "42.3M · 96.9%"]
        XCTAssertEqual(labels(priced, visible: false), hidden)
        XCTAssertEqual(labels(try snapshot(cost: 70.74, mode: .hide)), hidden)
        XCTAssertEqual(labels(nil), Array(repeating: "", count: styles.count))
        let sample = MenuBarLabelFormatter.sample
        XCTAssertEqual(styles.map {
            MenuBarLabelFormatter.format(style: $0, today: sample, resolvedTodayCost: sample.cost,
                                         costVisible: true, locale: Locale(identifier: "zh-Hans"))
        }, expected)
    }

    func testUnpricedAndMixedToday() throws {
        for cost in [0.0, nil] {
            let unpriced = try snapshot(cost: cost, missing: true)
            XCTAssertEqual(unpriced.popover.dailyBars.last?.provenance, .unpriced)
            XCTAssertNil(unpriced.popover.resolvedTodayCost)
            XCTAssertEqual(labels(unpriced), ["", "—", "42.3M", "96.9%", "— · 42.3M", "42.3M · 96.9%", "— · 96.9%"])
        }
        let mixed = try snapshot(cost: 70.74, missing: true)
        XCTAssertEqual(mixed.popover.dailyBars.last?.provenance, .unpriced)
        XCTAssertEqual(mixed.popover.resolvedTodayCost, 70.74)
        XCTAssertEqual(labels(mixed), labels(try snapshot(cost: 70.74)))
    }

    func testZeroActivityAndOutputOnly() throws {
        let empty = try snapshot(cost: nil, active: false)
        XCTAssertEqual(empty.popover.resolvedTodayCost, 0)
        XCTAssertEqual(labels(empty), ["", "$0.00", "0", "—", "$0.00 · 0", "0 · —", "$0.00 · —"])
        let output = UsageAmount(output: 5, totalTokens: 5)
        XCTAssertEqual(MenuBarLabelFormatter.format(style: .tokensAndCache, today: output, resolvedTodayCost: nil,
                                                    costVisible: true, locale: locale), "5 · —")
    }

    func testMissingOrMismatchedDailyBarFallsBackToToday() throws {
        let old = try snapshot(cost: 0, missing: true).popover
        for bars in [[], old.dailyBars] {
            let summary = PopoverSummary(today: MenuBarLabelFormatter.sample, last7d: old.last7d,
                                         last30d: old.last30d, dailyBars: bars, topModels: [])
            XCTAssertEqual(summary.resolvedTodayCost, 70.74)
        }
    }

    func testStyleCoding() throws {
        let aliases = ["iconOnly", "todayCost", "todayTokens", "cacheHit", "costAndTokens", "tokensAndCache", "costAndCache"]
        for (style, alias) in zip(styles, aliases) {
            let encoded = try JSONEncoder().encode(style)
            XCTAssertEqual(try JSONDecoder().decode(String.self, from: encoded), style.rawValue)
            XCTAssertEqual(try JSONDecoder().decode(MenuBarLabelStyle.self, from: encoded), style)
            XCTAssertEqual(try JSONDecoder().decode(MenuBarLabelStyle.self, from: JSONEncoder().encode(alias)), style)
        }
    }

    func testLegacyPreferencesKeepUnrelatedSettings() throws {
        let json = """
        {"executable":"Auto-detect (ccusage)", "path":"/usr/local/bin/ccusage", "menuLabel":"Cost & block",
         "interval":300, "offline":false, "cost":"calculate", "budget":47.5, "showMenu":false,
         "hideDock":true, "appearance":"Dark", "language":"zhHans"}
        """
        let prefs = try JSONDecoder().decode(Preferences.self, from: Data(json.utf8))
        XCTAssertEqual(prefs.menuLabel, .todayCost)
        XCTAssertEqual(prefs.interval, 300)
        XCTAssertFalse(prefs.offline)
        XCTAssertEqual(prefs.cost, .calculate)
        XCTAssertEqual(prefs.budget, 47.5)
        XCTAssertFalse(prefs.showMenu)
        XCTAssertTrue(prefs.hideDock)
        XCTAssertEqual(prefs.appearance, .dark)
        XCTAssertEqual(prefs.language, .zhHans)
        let encoded = try JSONEncoder().encode(prefs)
        let keys = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        XCTAssertNil(keys["executable"])
        XCTAssertNil(keys["path"])
        XCTAssertEqual(try JSONDecoder().decode(Preferences.self, from: encoded), prefs)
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
        for legacy in ["cost", "blockPercent", "5h Block %", "Cost & block", "block", "both", "unknownLegacy"] {
            XCTAssertEqual(try decodeStyle(legacy), .todayCost, "Expected legacy \(legacy) to decode as .todayCost")
        }
    }
}
