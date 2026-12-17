import XCTest
@testable import TokenStatsCore

final class DashboardProjectorTests: XCTestCase {
    let utc = DashboardProjector.calendar(timeZone: TimeZone(secondsFromGMT: 0)!)
    func testLocalRangesAndChartOverlap() throws {
        let payload = try fixturePayload()
        for zone in ["UTC", "Asia/Shanghai"] {
            let calendar = DashboardProjector.calendar(timeZone: TimeZone(identifier: zone)!)
            for (range, count) in [(TimeRange.today, 1), (.last7d, 7), (.last30d, 12), (.thisMonth, 11), (.allTime, 12), (.custom(start: fixedNow, end: fixedNow.addingTimeInterval(86400)), 1)] {
                var f = DashboardFilter()
                f.timeRange = range
                let s = DashboardProjector.project(payload: payload, filter: f, now: fixedNow, calendar: calendar)
                XCTAssertEqual(s.ledger.count, count)
                XCTAssertTrue(s.range.contains(fixedNow))
                XCTAssertFalse(s.range.contains(s.range.upperBound))
                XCTAssertEqual(s.totals.totalTokens, payload.unified.daily.suffix(count).reduce(0) { $0 + $1.totalTokens })
                if range == .last7d { XCTAssertEqual(s.rangeLabel, "Dec 5 – Dec 11, 2026") }
            }
            var f = DashboardFilter()
            f.granularity = .weekly
            XCTAssertEqual(DashboardProjector.project(payload: payload, filter: f, now: fixedNow, calendar: calendar).ledger.map(\.period), ["2026-11-30", "2026-12-07"])
            f.granularity = .monthly
            XCTAssertEqual(DashboardProjector.project(payload: payload, filter: f, now: fixedNow, calendar: calendar).ledger.map(\.period), ["2026-12"])
        }
    }
    func testGroupedBucketsContainOnlySelectedDays() throws {
        let payload = try fixturePayload()
        var calendar = utc
        calendar.firstWeekday = 1 // Sunday; the raw CLI fixture uses Monday.
        for range in [TimeRange.today, .last7d, .last30d, .thisMonth] {
            for agent in [nil, "codex"] as [String?] {
                var filter = DashboardFilter()
                filter.agent = agent
                filter.timeRange = range
                let daily = DashboardProjector.project(payload: payload, filter: filter, now: fixedNow, calendar: calendar).ledger
                for unit in [Granularity.weekly, .monthly] {
                    filter.granularity = unit
                    let grouped = DashboardProjector.project(payload: payload, filter: filter, now: fixedNow, calendar: calendar).ledger
                    let component: Calendar.Component = unit == .weekly ? .weekOfYear : .month
                    let expected = Dictionary(grouping: daily) { calendar.dateInterval(of: component, for: $0.date)!.start }
                    XCTAssertEqual(grouped.map(\.date), expected.keys.sorted())
                    XCTAssertEqual(grouped.reduce(0) { $0 + $1.usage.totalTokens }, daily.reduce(0) { $0 + $1.usage.totalTokens })
                    for bucket in grouped {
                        let days = try XCTUnwrap(expected[bucket.date])
                        XCTAssertEqual(bucket.usage, days.reduce(into: UsageAmount()) { $0.add($1.usage) })
                        var agents: [String: UsageAmount] = [:]
                        for day in days {
                            for (id, usage) in day.byAgent { agents[id, default: .init()].add(usage) }
                        }
                        XCTAssertEqual(bucket.byAgent, agents)
                        XCTAssertEqual(bucket.models, Set(days.flatMap(\.models)).sorted())
                        XCTAssertEqual(bucket.provenance.rawValue, days.map(\.provenance.rawValue).max())
                    }
                    if range == .today { XCTAssertEqual(grouped.first?.period, unit == .weekly ? "2026-12-06" : "2026-12") }
                }
            }
        }
    }
    func testSparseTrendUsesCalendarDaysAndLongOverviewUsesDailyData() throws {
        var p = try fixturePayload(), f = DashboardFilter()
        p.unified.daily = Array(p.unified.daily.suffix(2))
        p.unified.daily[0].period = "2026-09-01"
        for mode in [CostMode.auto, .hide] {
            f.costMode = mode
            for (range, days) in [(TimeRange.last7d, 7), (.allTime, 102)] {
                f.timeRange = range
                let s = DashboardProjector.project(payload: p, filter: f, now: fixedNow, calendar: utc)
                let total = mode == .hide ? Double(s.totals.totalTokens) : try XCTUnwrap(s.totals.cost)
                XCTAssertEqual(try XCTUnwrap(s.trendAverage), total / Double(days), accuracy: 1e-9)
                XCTAssertEqual(s.overviewBuckets.reduce(0) { $0 + $1.usage.totalTokens }, s.totals.totalTokens)
            }
        }
    }
    func testRawRollupFallbackRequiresAbsentDailySection() throws {
        var p = try fixturePayload(), f = DashboardFilter()
        f.timeRange = .today
        p.unified.daily.removeLast() // An empty selection must not pull in earlier days.
        for unit in [Granularity.weekly, .monthly] {
            f.granularity = unit
            XCTAssertTrue(DashboardProjector.project(payload: p, filter: f, now: fixedNow, calendar: utc).ledger.isEmpty)
            var sparse = p
            sparse.unified.daily = []
            let rows = DashboardProjector.project(payload: sparse, filter: f, now: fixedNow, calendar: utc).ledger
            let raw = unit == .weekly ? p.unified.weekly : p.unified.monthly
            XCTAssertEqual(rows.map(\.usage.totalTokens), [try XCTUnwrap(raw.last).totalTokens])
        }
    }
    func testDSTAndFractionalOffset() throws {
        var payload = try fixturePayload(), f = DashboardFilter()
        f.timeRange = .today
        for (zone, period, instant, hours) in [("America/New_York", "2026-03-08", "2026-03-08T12:00:00Z", 23),
                                               ("America/New_York", "2026-11-01", "2026-11-01T12:00:00Z", 25),
                                               ("Asia/Kathmandu", "2026-12-12", "2026-12-11T18:15:00Z", 24)] {
            payload.unified.daily[0].period = period
            let now = try Date.ISO8601FormatStyle().parse(instant)
            let cal = DashboardProjector.calendar(timeZone: TimeZone(identifier: zone)!)
            let s = DashboardProjector.project(payload: payload, filter: f, now: now, calendar: cal)
            XCTAssertEqual(s.range.upperBound.timeIntervalSince(s.range.lowerBound), Double(hours * 3600))
            XCTAssertEqual(s.ledger.first?.date, s.range.lowerBound)
            if zone == "Asia/Kathmandu" { XCTAssertEqual(s.range.lowerBound, now) }
        }
    }
    func testSlicesKPIsAndDelta() throws {
        let p = try fixturePayload()
        var f = DashboardFilter()
        f.timeRange = .today
        let s = DashboardProjector.project(payload: p, filter: f, now: fixedNow, calendar: utc)
        let day = p.unified.daily[11], prev = p.unified.daily[10]
        XCTAssertEqual(s.tokenDeltaPercent!, 100 * Double(day.totalTokens - prev.totalTokens) / Double(prev.totalTokens), accuracy: 1e-9)
        XCTAssertEqual(s.costDeltaPercent!, 100 * (day.totalCost! - prev.totalCost!) / prev.totalCost!, accuracy: 1e-9)
        XCTAssertEqual(s.totals.cacheHitPercent, 100 * Double(day.cacheReadTokens) / Double(day.inputTokens + day.cacheCreationTokens + day.cacheReadTokens), accuracy: 1e-9)
        var count = 0
        for a in day.agents {
            f.agent = a.agent
            let filtered = DashboardProjector.project(payload: p, filter: f, now: fixedNow, calendar: utc)
            XCTAssertEqual(filtered.totals.totalTokens, a.totalTokens)
            XCTAssertEqual(filtered.trend.first?.totalTokens, a.totalTokens)
            XCTAssertEqual(filtered.ledger[0].agentLabel, DashboardProjector.agentName(a.agent))
            XCTAssertEqual(Set(filtered.models.map(\.name)), Set(a.modelBreakdowns.map(\.modelName)))
            count += filtered.totals.totalTokens
        }
        XCTAssertEqual(count, s.totals.totalTokens)
        XCTAssertEqual(s.activeAgentCount, day.agents.filter { $0.totalTokens > 0 }.count)
    }
    func testHideCostAcrossSnapshot() throws {
        let p = try fixturePayload()
        var f = DashboardFilter()
        f.timeRange = .allTime
        f.costMode = .hide
        f.dailyBudget = 30
        let s = DashboardProjector.project(payload: p, filter: f, now: fixedNow, calendar: utc)
        XCTAssertFalse(s.costVisible)
        XCTAssertNil(s.estimatedCacheSavings)
        XCTAssertEqual(s.trend[0].value, Double(s.ledger[0].usage.totalTokens))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(s)) as? [String: Any])
        let forbidden: Set<String> = ["cost", "costShare", "dailyBudget", "peakDayCost", "costDeltaPercent", "estimatedCacheSavings", "context7dAvgCost", "priorDayResolvedCost", "unfilteredDayResolvedCost", "resolvedCost"]
        func inspect(_ value: Any) {
            if let dict = value as? [String: Any] {
                XCTAssertTrue(Set(dict.keys).isDisjoint(with: forbidden))
                dict.values.forEach(inspect)
            } else if let array = value as? [Any] { array.forEach(inspect) }
        }
        inspect(json)
        XCTAssertNil(s.peakDayCost)
        XCTAssertGreaterThan(s.activeDays, 0)
        XCTAssertNotNil(s.peakDayTokens)
        XCTAssertNotNil(s.dailyAvgTokens)
        XCTAssertTrue(s.costSparkline.isEmpty)
        XCTAssertTrue(s.models.contains { $0.provenance == .unpriced })
    }
    func testChartSeriesFillsInactiveWeeksAndMonthsAcrossDST() throws {
        let calendar = DashboardProjector.calendar(timeZone: try XCTUnwrap(TimeZone(identifier: "America/New_York")))
        func date(_ month: Int, _ day: Int) -> Date {
            calendar.date(from: DateComponents(year: 2026, month: month, day: day))!
        }
        func bucket(_ date: Date, _ tokens: Int, _ cost: Double) -> UsageBucket {
            UsageBucket(date: date, period: "", usage: UsageAmount(totalTokens: tokens, cost: cost),
                        byAgent: [:], agentLabel: "", models: [], provenance: .calculated)
        }
        // Use dates inside each period to exercise the same start normalization as pointer selection.
        for (unit, first, last, starts, end) in [
            (Granularity.weekly, date(3, 4), date(3, 20), [date(3, 2), date(3, 9), date(3, 16)], date(3, 23)),
            (.monthly, date(2, 28), date(4, 15), [date(2, 1), date(3, 1), date(4, 1)], date(5, 1)),
            (.daily, date(3, 7), date(3, 9), [date(3, 7), date(3, 8), date(3, 9)], date(3, 10))
        ] {
            let samples = [bucket(last, 30, 3), bucket(first, 10, 1)]
            let series = UsageBucket.chartSeries(samples, domain: starts[0]...end, unit: unit, calendar: calendar)
            XCTAssertEqual(series.map { unit.periodStart($0.date, calendar: calendar) }, starts)
            XCTAssertEqual(series.map(\.usage.totalTokens), [10, 0, 30])
            XCTAssertEqual(series.map(\.usage.cost), [1, 0, 3])
        }
    }

    func testChartSeriesFallsBackToSparseSamplesBeyondLimit() throws {
        let snapshot = DashboardProjector.project(payload: try fixturePayload(), filter: .init(), now: fixedNow, calendar: utc)
        let samples = [try XCTUnwrap(snapshot.ledger.first), try XCTUnwrap(snapshot.ledger.last)]
        let start = snapshot.range.lowerBound
        let end = try XCTUnwrap(utc.date(byAdding: .year, value: 10, to: start))
        XCTAssertEqual(UsageBucket.chartSeries(samples, domain: start...end, unit: .daily, calendar: utc), samples)
        let week = start...snapshot.range.upperBound
        XCTAssertEqual(UsageBucket.chartSeries(samples, domain: week, unit: .daily, calendar: utc, maxPeriods: 7).count, 7)
        XCTAssertEqual(UsageBucket.chartSeries(samples, domain: week, unit: .daily, calendar: utc, maxPeriods: 6), samples)
    }

    func testChartCostSegmentsBreakAtOmittedAndUnpricedActiveDays() throws {
        var payload = try fixturePayload()
        let days = Array(payload.unified.daily.suffix(7))
        let template = try XCTUnwrap(days.first?.modelBreakdowns.first)
        func day(_ index: Int, cost: Double?, missing: Bool = false) -> CCUsagePeriodRow {
            var row = days[index]
            var model = template
            model.storedCost = nil
            model.missingPricing = missing
            model.cost = cost
            row.modelBreakdowns = [model]
            row.totalCost = cost
            return row
        }
        // Day 1 is absent. Day 2 omits cost, and day 4 reports a placeholder zero.
        payload.unified.daily = [day(0, cost: 2), day(2, cost: nil), day(3, cost: 0),
                                 day(4, cost: 0, missing: true), day(5, cost: 3, missing: true), day(6, cost: 1)]
        let snapshot = DashboardProjector.project(payload: payload, filter: .init(), now: fixedNow, calendar: utc)
        let full = UsageBucket.chartSeries(snapshot.ledger, domain: snapshot.range.lowerBound...snapshot.range.upperBound,
                                           unit: .daily, calendar: utc)
        for buckets in [full, snapshot.popover.dailyBars] {
            XCTAssertEqual(buckets.map(\.resolvedChartCost), [2, 0, nil, 0, nil, 3, 1])
            let segments = UsageBucket.chartCostSegments(buckets)
            XCTAssertEqual(segments.map { $0.map(\.index) }, [[0, 1], [3], [5, 6]])
            XCTAssertEqual(segments.map { $0.map(\.cost) }, [[2, 0], [0], [3, 1]])
        }
        XCTAssertEqual(snapshot.popover.resolvedWeekCost, 6)
        XCTAssertTrue(UsageBucket.chartCostSegments([]).isEmpty)

        payload.unified.daily = [day(2, cost: nil), day(4, cost: 0, missing: true)]
        let unknown = DashboardProjector.project(payload: payload, filter: .init(), now: fixedNow, calendar: utc)
        XCTAssertTrue(UsageBucket.chartCostSegments(unknown.ledger).isEmpty)
        XCTAssertNil(unknown.popover.resolvedWeekCost)
        XCTAssertNil(unknown.resolvedTotalCost)
        payload.unified.daily = []
        let inactive = DashboardProjector.project(payload: payload, filter: .init(), now: fixedNow, calendar: utc)
        XCTAssertEqual(inactive.popover.resolvedWeekCost, 0)
    }

    func testSingleMissingPriceBreakdownPreservesKnownSpend() throws {
        var row = try XCTUnwrap(fixturePayload().unified.daily.flatMap(\.modelBreakdowns).first)
        row.storedCost = nil
        row.missingPricing = true
        row.cost = 3
        var accumulator = ModelAccumulator()
        accumulator.add([row], showCost: true)
        let model = try XCTUnwrap(accumulator.models[row.modelName])
        XCTAssertTrue(model.hasUnpricedUsage)
        XCTAssertTrue(model.hasPricedUsage)
        XCTAssertTrue(model.isPartiallyPriced)
        XCTAssertFalse(model.isFullyUnpriced)
        XCTAssertEqual(model.usage.cost, 3)
    }

    func testResolvedTotalCostDistinguishesUnpricedFromFreeAndPaidUsage() throws {
        var payload = try fixturePayload()
        var day = try XCTUnwrap(payload.unified.daily.last)
        var row = try XCTUnwrap(day.modelBreakdowns.first)
        row.storedCost = nil
        for (missing, cost, expected) in [(true, 0.0, nil as Double?), (false, 0.0, 0.0), (false, 3.0, 3.0)] {
            row.missingPricing = missing
            row.cost = cost
            day.totalCost = cost
            day.modelBreakdowns = [row]
            payload.unified.daily = [day]
            let snapshot = DashboardProjector.project(payload: payload, filter: .init(), now: fixedNow, calendar: utc)
            XCTAssertEqual(snapshot.totals.cost, cost)
            XCTAssertEqual(snapshot.resolvedTotalCost, expected)
            XCTAssertEqual(snapshot.popover.resolvedWeekCost, expected)
        }
    }

    func testPricingCoverageIsIndependentOfStoredAndFreePrices() throws {
        var payload = try fixturePayload()
        let template = try XCTUnwrap(payload.unified.daily.flatMap(\.modelBreakdowns).first)
        payload.unified.daily = Array(payload.unified.daily.suffix(2))
        var missing = template
        missing.storedCost = nil
        missing.missingPricing = true
        missing.cost = 0
        payload.unified.daily[1].modelBreakdowns = [missing]
        for stored in [true, false] {
            var priced = template
            priced.storedCost = stored ? 5 : nil
            priced.cost = stored ? 5 : 0
            priced.estimatedPricing = false
            priced.missingPricing = false
            payload.unified.daily[0].modelBreakdowns = [priced]
            let snapshot = DashboardProjector.project(payload: payload, filter: .init(), now: fixedNow, calendar: utc)
            let model = try XCTUnwrap(snapshot.models.first)
            XCTAssertTrue(model.hasPricedUsage)
            XCTAssertTrue(model.hasUnpricedUsage)
            XCTAssertTrue(model.isPartiallyPriced)
            XCTAssertFalse(model.isFullyUnpriced)
            XCTAssertEqual(model.provenance, stored ? .stored : .unpriced)
            XCTAssertEqual(model.usage.cost, stored ? 5 : 0)
            XCTAssertTrue(snapshot.models.contains(where: \.hasUnpricedUsage))
        }
    }

    func testOtherSliceCombinesCoverageFromDifferentModels() throws {
        var payload = try fixturePayload()
        let template = try XCTUnwrap(payload.unified.daily.flatMap(\.modelBreakdowns).first)
        let last = payload.unified.daily.count - 1
        payload.unified.daily[last].modelBreakdowns = (0..<8).map { index in
            var row = template
            row.modelName = "M\(index)"
            row.storedCost = nil
            row.missingPricing = index == 7
            row.cost = Double(7 - index)
            return row
        }
        var filter = DashboardFilter()
        filter.timeRange = .today
        let snapshot = DashboardProjector.project(payload: payload, filter: filter, now: fixedNow, calendar: utc)
        let other = try XCTUnwrap(snapshot.donut.last)
        XCTAssertEqual(other.name, "Other")
        XCTAssertTrue(other.isPartiallyPriced)
        XCTAssertEqual(other.usage.cost, 1)
    }

    func testMixedPricingKeepsSpendAndRanksFreeBeforeFullyUnpriced() throws {
        var payload = try fixturePayload()
        let template = try XCTUnwrap(payload.unified.daily.flatMap(\.modelBreakdowns).first)
        func row(_ name: String, tokens: Int, cost: Double, missing: Bool) -> CCUsageModelBreakdown {
            var model = template
            model.modelName = name
            model.inputTokens = tokens
            model.outputTokens = 0
            model.cacheReadTokens = 0
            model.cacheCreationTokens = 0
            model.storedCost = nil
            model.cost = cost
            model.missingPricing = missing
            return model
        }
        payload.unified.daily = Array(payload.unified.daily.suffix(2))
        payload.unified.daily[0].modelBreakdowns = [
            row("mixed", tokens: 500_000, cost: 12, missing: false),
            row("free", tokens: 1, cost: 0, missing: false)
        ]
        payload.unified.daily[1].modelBreakdowns = [
            row("mixed", tokens: 500_000, cost: 0, missing: true),
            row("unknown", tokens: 2_000_000, cost: 0, missing: true)
        ]
        let snapshot = DashboardProjector.project(payload: payload, filter: .init(), now: fixedNow, calendar: utc)
        let ranked = snapshot.modelDistribution(byCost: true).ranked
        XCTAssertEqual(snapshot.models.map(\.name), ["mixed", "free", "unknown"])
        XCTAssertEqual(ranked.map(\.name), snapshot.models.map(\.name))
        XCTAssertEqual(ranked.map(\.isFullyUnpriced), [false, false, true])
        let mixed = try XCTUnwrap(ranked.first)
        XCTAssertEqual(mixed.provenance, .unpriced)
        XCTAssertEqual(mixed.usage.cost, 12)
        XCTAssertEqual(mixed.dollarsPerMillion, 12)
        XCTAssertEqual(mixed.costShare, 1)
        XCTAssertEqual(snapshot.modelDistribution(byCost: false).ranked.map(\.name), ["unknown", "mixed", "free"])
    }

    func testCompositeScale() {
        let scale = UsageChartScale(tokens: 990, cost: 17, average: 21)
        XCTAssertEqual(scale.tokenUpper, 1000)
        XCTAssertEqual(scale.costUpper, 24)
        XCTAssertEqual(scale.scaledCost(12), 500)
        for tick in 0...4 {
            XCTAssertEqual(scale.cost(at: Double(tick) * 250), Double(tick) * 6)
        }
        let empty = UsageChartScale(tokens: 0, cost: 0)
        XCTAssertEqual(empty.scaledCost(0), 0)
        XCTAssertGreaterThanOrEqual(empty.tokenUpper, 4)
        XCTAssertGreaterThanOrEqual(empty.costUpper, 0.04)
    }

    func testRankingUsesSecondaryMetricBeforeName() throws {
        var payload = try fixturePayload()
        let template = try XCTUnwrap(payload.unified.daily.flatMap(\.modelBreakdowns).first)
        let inputs = [("alpha-model", 10_000_000, 0.0), ("gpt-6.3-astra", 100_000_000, 0.0),
                      ("a", 50, 1.0), ("z", 50, 5.0), ("b", 50, 1.0)]
        let rows = inputs.map { name, tokens, cost in
            var model = template
            model.modelName = name
            model.inputTokens = tokens
            model.outputTokens = 0
            model.cacheReadTokens = 0
            model.cacheCreationTokens = 0
            model.cost = cost
            model.storedCost = nil
            model.missingPricing = cost == 0
            return model
        }
        var accumulator = ModelAccumulator()
        accumulator.add(rows, showCost: true)
        payload.unified.daily[payload.unified.daily.count - 1].modelBreakdowns = rows
        var filter = DashboardFilter()
        filter.timeRange = .today
        let snapshot = DashboardProjector.project(payload: payload, filter: filter, now: fixedNow, calendar: utc)
        for byCost in [true, false] {
            let expected = byCost ? ["z", "a", "b", "gpt-6.3-astra", "alpha-model"]
                                  : ["gpt-6.3-astra", "alpha-model", "z", "a", "b"]
            XCTAssertEqual(accumulator.ranked(byCost: byCost).map(\.name), expected)
            XCTAssertEqual(snapshot.modelDistribution(byCost: byCost).ranked.map(\.name), expected)
        }
    }

    func testTokenRankingRebuildsDonutAndPreservesCostShares() throws {
        var payload = try fixturePayload()
        let template = try XCTUnwrap(payload.unified.daily.flatMap(\.modelBreakdowns).first)
        let last = payload.unified.daily.count - 1
        payload.unified.daily[last].modelBreakdowns = (1...8).map { index in
            var model = template
            model.modelName = "M\(index)"
            model.inputTokens = min(index, 7)
            model.outputTokens = 1
            model.cacheReadTokens = 2
            model.cacheCreationTokens = 0
            model.cost = Double(9 - index)
            return model
        }
        var filter = DashboardFilter()
        filter.timeRange = .today
        let snapshot = DashboardProjector.project(payload: payload, filter: filter, now: fixedNow, calendar: utc)
        let cost = snapshot.modelDistribution(byCost: true)
        XCTAssertEqual(cost.ranked, snapshot.models)
        XCTAssertEqual(cost.donut, snapshot.donut)
        XCTAssertEqual(cost.ranked.first?.name, "M1")

        let tokens = snapshot.modelDistribution(byCost: false)
        XCTAssertEqual(tokens.ranked.map(\.name), ["M7", "M8", "M6", "M5", "M4", "M3", "M2", "M1"])
        XCTAssertEqual(tokens.ranked.map(\.colorIndex), Array(0..<8))
        XCTAssertEqual(tokens.donut.map(\.name), tokens.ranked.prefix(6).map(\.name) + ["Other"])
        let other = try XCTUnwrap(tokens.donut.last)
        XCTAssertEqual(other.usage, UsageAmount(input: 3, output: 2, cacheRead: 4, cacheWrite: 0, totalTokens: 9, cost: 15))
        XCTAssertEqual(other.tokenShare, 9.0 / 59, accuracy: 1e-10)
        XCTAssertEqual(try XCTUnwrap(other.costShare), 15.0 / 36, accuracy: 1e-10)
    }

    func testModelPrecedenceAndTiers() throws {
        var p = try fixturePayload()
        var m = try XCTUnwrap(p.unified.daily.flatMap(\.modelBreakdowns).first { $0.tierBreakdowns?.isEmpty == false })
        var f = DashboardFilter()
        f.timeRange = .today
        for expected in [PricingProvenance.calculated, .estimated, .unpriced, .stored] {
            var models = [m]
            switch expected {
            case .calculated: break
            case .estimated: m.estimatedPricing = true
            case .unpriced: m.missingPricing = true
            case .stored: m.storedCost = 0
            }
            models.append(m)
            p.unified.daily[11].modelBreakdowns = models
            let model = try XCTUnwrap(DashboardProjector.project(payload: p, filter: f, now: fixedNow, calendar: utc).models.first)
            XCTAssertEqual(model.provenance, expected)
            XCTAssertEqual(model.usage.input, m.inputTokens * 2)
            XCTAssertEqual(model.tokenShare, 1)
            XCTAssertEqual(model.costShare, 1)
            XCTAssertEqual(model.tiers[m.tierBreakdowns![0].tier]?.input, m.tierBreakdowns![0].inputTokens * 2)
        }
    }
    func testHeatmapAndPopover() throws {
        let p = try fixturePayload()
        let f = DashboardFilter()
        let s = DashboardProjector.project(payload: p, filter: f, now: fixedNow, calendar: utc)
        XCTAssertEqual(s.heatmap.weeks.count, 16)
        XCTAssertTrue(s.heatmap.weeks.allSatisfy { $0.count == 7 && utc.component(.weekday, from: $0[0].date) == 2 })
        let cells = s.heatmap.weeks.flatMap { $0 }
        XCTAssertEqual(cells.map(\.intensity).max(), 4)
        XCTAssertTrue(cells.allSatisfy { ($0.tokens == 0) == ($0.intensity == 0) })
        XCTAssertEqual(s.popover.dailyBars.map(\.period), ["Sat", "Sun", "Mon", "Tue", "Wed", "Thu", "Fri"])
        XCTAssertEqual(s.popover.last7d, s.totals)
        XCTAssertEqual(s.popover.topModels.count, 4)
        XCTAssertEqual(s.donut.last?.name, "Other")
    }
    func testDailyAverageActiveDaysAndPeakMetrics() throws {
        var p = try fixturePayload(), f = DashboardFilter()
        // Keep 2 active days inside last 7 days + 1 zero-token day so activeDays ignores zero rows.
        var zeroDay = p.unified.daily[9]
        zeroDay.period = "2026-12-08"
        zeroDay.inputTokens = 0
        zeroDay.outputTokens = 0
        zeroDay.cacheCreationTokens = 0
        zeroDay.cacheReadTokens = 0
        zeroDay.totalTokens = 0
        zeroDay.totalCost = 0
        zeroDay.agents = []
        let dayA = p.unified.daily[10] // 2026-12-10
        let dayB = p.unified.daily[11] // 2026-12-11
        p.unified.daily = [zeroDay, dayA, dayB]

        f.timeRange = .last7d
        f.costMode = .auto
        let costSnap = DashboardProjector.project(payload: p, filter: f, now: fixedNow, calendar: utc)
        XCTAssertEqual(costSnap.activeDays, 2)
        XCTAssertEqual(try XCTUnwrap(costSnap.peakDayCost), max(dayA.totalCost ?? 0, dayB.totalCost ?? 0), accuracy: 1e-9)
        XCTAssertEqual(costSnap.peakDayTokens, max(dayA.totalTokens, dayB.totalTokens))
        XCTAssertEqual(try XCTUnwrap(costSnap.dailyAvgTokens), Double(dayA.totalTokens + dayB.totalTokens) / 7.0, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(costSnap.trendAverage), ((dayA.totalCost ?? 0) + (dayB.totalCost ?? 0)) / 7.0, accuracy: 1e-9)

        f.costMode = .hide
        let tokenSnap = DashboardProjector.project(payload: p, filter: f, now: fixedNow, calendar: utc)
        XCTAssertEqual(tokenSnap.activeDays, 2)
        XCTAssertNil(tokenSnap.peakDayCost)
        XCTAssertEqual(tokenSnap.peakDayTokens, max(dayA.totalTokens, dayB.totalTokens))
        XCTAssertEqual(try XCTUnwrap(tokenSnap.dailyAvgTokens), Double(dayA.totalTokens + dayB.totalTokens) / 7.0, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(tokenSnap.trendAverage), try XCTUnwrap(tokenSnap.dailyAvgTokens), accuracy: 1e-9)

        // Empty selection produces 0 active days and nil averages/peaks.
        p.unified.daily = []
        f.timeRange = .today
        let emptySnap = DashboardProjector.project(payload: p, filter: f, now: fixedNow, calendar: utc)
        XCTAssertEqual(emptySnap.activeDays, 0)
        XCTAssertNil(emptySnap.peakDayCost)
        XCTAssertNil(emptySnap.peakDayTokens)
        XCTAssertNil(emptySnap.dailyAvgTokens)
        XCTAssertNil(emptySnap.trendAverage)
    }
    func testSessionsAndProjects() throws {
        let p = try fixturePayload()
        var f = DashboardFilter()
        f.timeRange = .allTime
        for sort in [UsageSort.tokens, .cost, .lastActive, .name] {
            f.sort = sort
            let s = DashboardProjector.project(payload: p, filter: f, now: fixedNow, calendar: utc)
            XCTAssertEqual(s.sessions.count, 12)
            XCTAssertEqual(s.projects.count, 3)
            let project = try XCTUnwrap(s.projects.first { $0.name == "project-b" })
            XCTAssertEqual(project.path, "/Users/user/Developer/project-b")
            XCTAssertEqual(project.daysActive, 2)
            for list in [s.sessions, s.projects] {
                switch sort {
                case .tokens: XCTAssertEqual(list.map(\.usage.totalTokens), list.map(\.usage.totalTokens).sorted(by: >))
                case .cost: XCTAssertEqual(list.compactMap(\.usage.cost), list.compactMap(\.usage.cost).sorted(by: >))
                case .lastActive: XCTAssertEqual(list.map(\.lastActive), list.map(\.lastActive).sorted(by: >))
                case .name: XCTAssertEqual(list.map(\.name), list.map(\.name).sorted())
                }
            }
        }
        f.agent = "codex"
        f.sessionSearch = p.unified.session.first { $0.agent == "codex" }!.period
        let s = DashboardProjector.project(payload: p, filter: f, now: fixedNow, calendar: utc)
        XCTAssertEqual(s.sessions.count, 1)
        XCTAssertNil(s.sessions[0].path)
        XCTAssertTrue(s.projects.isEmpty)
    }
    func testFormatting() {
        XCTAssertEqual(TDFormat.currency(142.86), "$142.86")
        XCTAssertEqual([84600000, 142000, 12400, 999].map(TDFormat.tokens), ["84.6M", "142K", "12.4K", "999"])
        XCTAssertEqual(TDFormat.percent(89.4), "89.4%")
        XCTAssertEqual(TDFormat.duration(minutes: 108), "1h 48m")
        XCTAssertEqual([0, 2, 180].map { TDFormat.age(since: fixedNow.addingTimeInterval(-$0), now: fixedNow) }, ["Just now", "2s ago", "3m ago"])
    }
}

extension DashboardProjectorTests {
    func testProjectionPerformance() throws {
        var p = try fixturePayload()
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.timeZone = utc.timeZone
        fmt.dateFormat = "yyyy-MM-dd"
        var template = p.unified.daily[0]
        let agents = ["claude", "codex", "gemini", "opencode"]
        template.agents = agents.map { id in
            var slice = template.agents[0]
            slice.agent = id
            return slice
        }
        p.unified.daily = (0..<400).map { day in
            var row = template
            row.period = fmt.string(from: fixedNow.addingTimeInterval(Double(day - 399) * 86400))
            return row
        }
        let iso = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
        let sessions = p.unified.session
        p.unified.session = (0..<5000).map { index in
            var row = sessions[index % sessions.count]
            row.agent = agents[index % 4]
            row.period = "session-\(index)"
            row.metadata?.lastActivity = iso.format(fixedNow.addingTimeInterval(-Double(index) * 6000))
            return row
        }
        var filter = DashboardFilter()
        filter.timeRange = .allTime
        let start = ProcessInfo.processInfo.systemUptime
        let snapshot = DashboardProjector.project(payload: p, filter: filter, now: fixedNow, calendar: utc)
        let elapsed = (ProcessInfo.processInfo.systemUptime - start) * 1000
        print(String(format: "Debug all-time projection (400 days, 4 agents, 5000 sessions): %.2f ms", elapsed))
        XCTAssertEqual(snapshot.sessions.count, 5000)
        XCTAssertEqual(snapshot.ledger.count, 400)
        XCTAssertLessThan(elapsed, 50, "Allow headroom for contended CI runners")
    }
}

extension DashboardProjectorTests {
    func testCustomExclusiveEndAppliesToSessionsAndDays() throws {
        var p = try fixturePayload(), filter = DashboardFilter()
        filter.timeRange = .custom(start: fixedNow.addingTimeInterval(-86400), end: fixedNow)
        let fmt = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
        let upper = utc.startOfDay(for: fixedNow)
        p.unified.session[0].metadata?.lastActivity = fmt.format(upper)
        p.unified.session[1].metadata?.lastActivity = fmt.format(upper.addingTimeInterval(-0.001))
        let result = DashboardProjector.project(payload: p, filter: filter, now: fixedNow, calendar: utc)
        XCTAssertEqual(result.ledger.map(\.period), ["2026-12-10"])
        XCTAssertEqual(result.sessions.map(\.id), [p.unified.session[1].period])
        XCTAssertEqual(result, DashboardProjector.project(payload: p, filter: filter, now: fixedNow, calendar: utc))
    }

    func testSingleDayProjectionContextAndSessionStats() throws {
        let payload = try fixturePayload()
        var filter = DashboardFilter()
        filter.timeRange = .today
        filter.dailyBudget = 25

        let todaySnap = DashboardProjector.project(payload: payload, filter: filter, now: fixedNow, calendar: utc)
        XCTAssertTrue(todaySnap.isSingleDay)
        XCTAssertTrue(todaySnap.isToday)
        XCTAssertEqual(todaySnap.contextBuckets.count, 7)
        XCTAssertEqual(todaySnap.contextBuckets.last?.date, todaySnap.range.lowerBound)
        XCTAssertEqual(todaySnap.priorDayUsage?.totalTokens, payload.unified.daily[10].totalTokens)
        XCTAssertEqual(try XCTUnwrap(todaySnap.priorDayUsage?.cost), try XCTUnwrap(payload.unified.daily[10].totalCost), accuracy: 1e-9)
        let expected7dCost = payload.unified.daily.suffix(7).compactMap(\.totalCost).reduce(0, +) / 7.0
        let expected7dTokens = Double(payload.unified.daily.suffix(7).reduce(0) { $0 + $1.totalTokens }) / 7.0
        XCTAssertEqual(try XCTUnwrap(todaySnap.context7dAvgCost), expected7dCost, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(todaySnap.context7dAvgTokens), expected7dTokens, accuracy: 1e-9)
        XCTAssertEqual(todaySnap.agentBreakdown.map(\.usage.totalTokens).reduce(0, +), todaySnap.totals.totalTokens)
        XCTAssertEqual(todaySnap.agentBreakdown.map(\.tokenShare).reduce(0, +), 1.0, accuracy: 1e-9)
        XCTAssertEqual(todaySnap.activeSessionCount, todaySnap.sessions.count)
        XCTAssertEqual(todaySnap.latestActivity, todaySnap.sessions.map(\.lastActive).max())

        // Session search must NOT affect activeSessionCount or latestActivity.
        var searched = filter
        searched.sessionSearch = "nonexistent-session-xyz"
        let searchedSnap = DashboardProjector.project(payload: payload, filter: searched, now: fixedNow, calendar: utc)
        XCTAssertTrue(searchedSnap.sessions.isEmpty)
        XCTAssertEqual(searchedSnap.activeSessionCount, todaySnap.activeSessionCount)
        XCTAssertEqual(searchedSnap.latestActivity, todaySnap.latestActivity)

        // Quiet morning: remove today's daily row and today's sessions.
        var quietPayload = payload
        quietPayload.unified.daily.removeLast()
        quietPayload.unified.session = quietPayload.unified.session.filter {
            !($0.metadata?.lastActivity?.hasPrefix("2026-12-11") ?? false)
        }
        let quietSnap = DashboardProjector.project(payload: quietPayload, filter: filter, now: fixedNow, calendar: utc)
        XCTAssertTrue(quietSnap.isSingleDay)
        XCTAssertTrue(quietSnap.isToday)
        XCTAssertEqual(quietSnap.totals.totalTokens, 0)
        XCTAssertEqual(quietSnap.contextBuckets.count, 7)
        XCTAssertEqual(quietSnap.contextBuckets.last?.usage.totalTokens, 0)
        XCTAssertGreaterThan(try XCTUnwrap(quietSnap.context7dAvgCost), 0)
        XCTAssertEqual(quietSnap.priorDayUsage?.totalTokens, payload.unified.daily[10].totalTokens)
        XCTAssertEqual(quietSnap.activeSessionCount, 0)
        XCTAssertNil(quietSnap.latestActivity)

        // Historical single-day (Yesterday)
        var yesterdayFilter = DashboardFilter()
        yesterdayFilter.timeRange = TimeRange.yesterday(now: fixedNow, calendar: utc)
        let ySnap = DashboardProjector.project(payload: payload, filter: yesterdayFilter, now: fixedNow, calendar: utc)
        XCTAssertTrue(ySnap.isSingleDay)
        XCTAssertFalse(ySnap.isToday)
        XCTAssertEqual(ySnap.contextBuckets.count, 7)
        XCTAssertEqual(ySnap.contextBuckets.last?.date, ySnap.range.lowerBound)
        XCTAssertEqual(ySnap.priorDayUsage?.totalTokens, payload.unified.daily[9].totalTokens)

        // Multi-day
        var weekFilter = DashboardFilter()
        weekFilter.timeRange = .last7d
        let weekSnap = DashboardProjector.project(payload: payload, filter: weekFilter, now: fixedNow, calendar: utc)
        XCTAssertFalse(weekSnap.isSingleDay)
        XCTAssertFalse(weekSnap.isToday)

        // Hide Cost on single-day
        var hideFilter = filter
        hideFilter.costMode = .hide
        let hideSnap = DashboardProjector.project(payload: payload, filter: hideFilter, now: fixedNow, calendar: utc)
        XCTAssertFalse(hideSnap.costVisible)
        XCTAssertNil(hideSnap.context7dAvgCost)
        XCTAssertNil(hideSnap.priorDayUsage?.cost)
        XCTAssertNil(hideSnap.dailyBudget)
        XCTAssertTrue(hideSnap.agentBreakdown.allSatisfy { $0.costShare == nil && $0.usage.cost == nil })
        XCTAssertTrue(hideSnap.contextBuckets.allSatisfy { $0.usage.cost == nil })
    }

    func testInspectPeriodDailyWeeklyMonthlyAndHideCost() throws {
        let payload = try fixturePayload()
        let filter = DashboardFilter()

        // Daily
        let today = utc.startOfDay(for: fixedNow)
        let dayInfo = try XCTUnwrap(
            DashboardProjector.inspectPeriod(payload: payload, bucketDate: today, unit: .daily, filter: filter, now: fixedNow, calendar: utc)
        )
        XCTAssertEqual(dayInfo.unit, .daily)
        XCTAssertEqual(dayInfo.date, today)
        XCTAssertEqual(dayInfo.usage.totalTokens, payload.unified.daily[11].totalTokens)
        XCTAssertEqual(try XCTUnwrap(dayInfo.resolvedCost), try XCTUnwrap(payload.unified.daily[11].totalCost), accuracy: 1e-9)
        XCTAssertFalse(dayInfo.models.isEmpty)
        XCTAssertFalse(dayInfo.byAgent.isEmpty)
        let expectedAvgCost = payload.unified.daily.suffix(7).compactMap(\.totalCost).reduce(0, +) / 7.0
        let expectedDelta = 100 * (try XCTUnwrap(dayInfo.resolvedCost) - expectedAvgCost) / expectedAvgCost
        XCTAssertEqual(try XCTUnwrap(dayInfo.vs7dAveragePercent), expectedDelta, accuracy: 1e-9)

        // Inactive day
        let emptyDay = try XCTUnwrap(utc.date(byAdding: .day, value: -60, to: today))
        let emptyInfo = try XCTUnwrap(
            DashboardProjector.inspectPeriod(payload: payload, bucketDate: emptyDay, unit: .daily, filter: filter, now: fixedNow, calendar: utc)
        )
        XCTAssertEqual(emptyInfo.usage.totalTokens, 0)
        XCTAssertEqual(emptyInfo.resolvedCost, 0)
        XCTAssertNil(emptyInfo.vs7dAveragePercent)
        XCTAssertEqual(emptyInfo.activeSessionCount, 0)

        // Weekly
        let weekInfo = try XCTUnwrap(
            DashboardProjector.inspectPeriod(payload: payload, bucketDate: today, unit: .weekly, filter: filter, now: fixedNow, calendar: utc)
        )
        XCTAssertEqual(weekInfo.unit, .weekly)
        XCTAssertNil(weekInfo.vs7dAveragePercent)
        XCTAssertGreaterThan(weekInfo.usage.totalTokens, dayInfo.usage.totalTokens)
        XCTAssertFalse(weekInfo.models.isEmpty)

        // Monthly
        let monthInfo = try XCTUnwrap(
            DashboardProjector.inspectPeriod(payload: payload, bucketDate: today, unit: .monthly, filter: filter, now: fixedNow, calendar: utc)
        )
        XCTAssertEqual(monthInfo.unit, .monthly)
        XCTAssertNil(monthInfo.vs7dAveragePercent)
        XCTAssertEqual(monthInfo.usage.totalTokens, payload.unified.daily.suffix(11).reduce(0) { $0 + $1.totalTokens })

        // Hide Cost mode
        var hidden = DashboardFilter()
        hidden.costMode = .hide
        let hiddenDay = try XCTUnwrap(
            DashboardProjector.inspectPeriod(payload: payload, bucketDate: today, unit: .daily, filter: hidden, now: fixedNow, calendar: utc)
        )
        XCTAssertNil(hiddenDay.resolvedCost)
        XCTAssertNil(hiddenDay.usage.cost)
        XCTAssertNil(hiddenDay.estimatedCacheSavings)
        XCTAssertTrue(hiddenDay.byAgent.allSatisfy { $0.costShare == nil && $0.usage.cost == nil })
        let expectedAvgTok = Double(payload.unified.daily.suffix(7).reduce(0) { $0 + $1.totalTokens }) / 7.0
        let expectedTokDelta = 100 * (Double(hiddenDay.usage.totalTokens) - expectedAvgTok) / expectedAvgTok
        XCTAssertEqual(try XCTUnwrap(hiddenDay.vs7dAveragePercent), expectedTokDelta, accuracy: 1e-9)
    }

    func testTimeRangeYesterdayAndStepDayIncludingDSTAndFutureClamp() throws {
        let today = utc.startOfDay(for: fixedNow)
        let tomorrow = try XCTUnwrap(utc.date(byAdding: .day, value: 1, to: today))
        let yesterday = try XCTUnwrap(utc.date(byAdding: .day, value: -1, to: today))

        XCTAssertEqual(TimeRange.yesterday(now: fixedNow, calendar: utc), .custom(start: yesterday, end: today))
        XCTAssertEqual(TimeRange.steppedSingleDay(from: today..<tomorrow, by: -1, now: fixedNow, calendar: utc), .custom(start: yesterday, end: today))
        XCTAssertEqual(TimeRange.steppedSingleDay(from: yesterday..<today, by: 1, now: fixedNow, calendar: utc), .today)
        // Future clamping
        XCTAssertEqual(TimeRange.steppedSingleDay(from: today..<tomorrow, by: 1, now: fixedNow, calendar: utc), .today)
        XCTAssertEqual(TimeRange.steppedSingleDay(from: today..<tomorrow, by: 5, now: fixedNow, calendar: utc), .today)
        // Multi-day returns nil
        XCTAssertNil(TimeRange.steppedSingleDay(from: yesterday..<tomorrow, by: -1, now: fixedNow, calendar: utc))

        // DST Spring Forward & Fall Back in America/New_York
        let ny = DashboardProjector.calendar(timeZone: try XCTUnwrap(TimeZone(identifier: "America/New_York")))
        let mar9 = try XCTUnwrap(ny.date(from: DateComponents(year: 2026, month: 3, day: 9)))
        let mar10 = try XCTUnwrap(ny.date(from: DateComponents(year: 2026, month: 3, day: 10)))
        if case .custom(let start, let end) = TimeRange.steppedSingleDay(from: mar9..<mar10, by: -1, now: mar10, calendar: ny) {
            XCTAssertEqual(end.timeIntervalSince(start), 23 * 3600)
        } else {
            XCTFail("Expected custom range for DST spring forward day")
        }

        let nov2 = try XCTUnwrap(ny.date(from: DateComponents(year: 2026, month: 11, day: 2)))
        let nov3 = try XCTUnwrap(ny.date(from: DateComponents(year: 2026, month: 11, day: 3)))
        if case .custom(let start, let end) = TimeRange.steppedSingleDay(from: nov2..<nov3, by: -1, now: nov3, calendar: ny) {
            XCTAssertEqual(end.timeIntervalSince(start), 25 * 3600)
        } else {
            XCTFail("Expected custom range for DST fall back day")
        }
    }

    func testClippedWeeklyMonthlyAndAgentScopedInspectPeriodAndEmptyDailyGuard() throws {
        let payload = try fixturePayload()

        // #2: Clipped partial weekly bucket matches displayed 7D ledger bucket exactly
        var weekFilter = DashboardFilter()
        weekFilter.timeRange = .last7d
        weekFilter.granularity = .weekly
        let weekSnap = DashboardProjector.project(payload: payload, filter: weekFilter, now: fixedNow, calendar: utc)
        let firstWeek = try XCTUnwrap(weekSnap.ledger.first)
        let clipped = try XCTUnwrap(
            DashboardProjector.inspectPeriod(
                payload: payload, bucketDate: firstWeek.date, unit: .weekly,
                filter: weekFilter, clipRange: weekSnap.range, now: fixedNow, calendar: utc)
        )
        let unclipped = try XCTUnwrap(
            DashboardProjector.inspectPeriod(
                payload: payload, bucketDate: firstWeek.date, unit: .weekly,
                filter: weekFilter, clipRange: nil, now: fixedNow, calendar: utc)
        )
        XCTAssertEqual(clipped.usage.totalTokens, firstWeek.usage.totalTokens)
        XCTAssertGreaterThan(unclipped.usage.totalTokens, clipped.usage.totalTokens)
        XCTAssertGreaterThanOrEqual(clipped.range.lowerBound, weekSnap.range.lowerBound)
        XCTAssertLessThanOrEqual(clipped.range.upperBound, weekSnap.range.upperBound)

        // #3: Missing daily section must NOT attribute monthly row to day 1 on .daily inspectPeriod
        var noDaily = payload
        noDaily.unified.daily = []
        let dec1 = try XCTUnwrap(utc.date(from: DateComponents(year: 2026, month: 12, day: 1)))
        let dailyFallback = try XCTUnwrap(
            DashboardProjector.inspectPeriod(
                payload: noDaily, bucketDate: dec1, unit: .daily, filter: DashboardFilter(), now: fixedNow, calendar: utc)
        )
        XCTAssertEqual(dailyFallback.usage.totalTokens, 0)
        XCTAssertTrue(dailyFallback.models.isEmpty)
        let monthlyFallback = try XCTUnwrap(
            DashboardProjector.inspectPeriod(
                payload: noDaily, bucketDate: dec1, unit: .monthly, filter: DashboardFilter(), now: fixedNow, calendar: utc)
        )
        XCTAssertGreaterThan(monthlyFallback.usage.totalTokens, 0)

        // #9: Agent override scopes inspectPeriod to that single agent
        let today = utc.startOfDay(for: fixedNow)
        let dayRow = payload.unified.daily[11]
        for slice in dayRow.agents {
            let scoped = try XCTUnwrap(
                DashboardProjector.inspectPeriod(
                    payload: payload, bucketDate: today, unit: .daily,
                    filter: DashboardFilter(), agentOverride: slice.agent, now: fixedNow, calendar: utc)
            )
            XCTAssertEqual(scoped.agent, slice.agent)
            XCTAssertEqual(scoped.usage.totalTokens, slice.totalTokens)
            XCTAssertEqual(scoped.byAgent.map(\.id), [slice.agent])
            XCTAssertEqual(Set(scoped.models.map(\.name)), Set(slice.modelBreakdowns.map(\.modelName)))
        }
    }

    func testUnpricedPriorDayAndOverviewProjectsIgnoreSessionSearch() throws {
        var payload = try fixturePayload()

        // #8: sessionSearch filters projects for SessionsView but NOT overviewProjects
        var searchFilter = DashboardFilter()
        searchFilter.timeRange = .allTime
        searchFilter.sessionSearch = "nonexistent-project-xyz"
        let searchSnap = DashboardProjector.project(payload: payload, filter: searchFilter, now: fixedNow, calendar: utc)
        XCTAssertTrue(searchSnap.projects.isEmpty)
        XCTAssertEqual(searchSnap.overviewProjects.count, 3)

        // #7: Unpriced prior day & unpriced 7d context never report $0.00 resolved cost
        let template = try XCTUnwrap(payload.unified.daily.flatMap(\.modelBreakdowns).first)
        for index in payload.unified.daily.indices {
            var model = template
            model.storedCost = nil
            model.missingPricing = true
            model.cost = 0
            payload.unified.daily[index].modelBreakdowns = [model]
            payload.unified.daily[index].totalCost = 0
            payload.unified.daily[index].agents = payload.unified.daily[index].agents.map { slice in
                var copy = slice
                copy.totalCost = 0
                copy.modelBreakdowns = [model]
                return copy
            }
        }
        var todayFilter = DashboardFilter()
        todayFilter.timeRange = .today
        let unpricedSnap = DashboardProjector.project(payload: payload, filter: todayFilter, now: fixedNow, calendar: utc)
        XCTAssertNil(unpricedSnap.resolvedTotalCost)
        XCTAssertNil(unpricedSnap.priorDayResolvedCost)
        XCTAssertNil(unpricedSnap.unfilteredDayResolvedCost)
        XCTAssertNil(unpricedSnap.context7dAvgCost)
    }

    func testUnfilteredDailyBudgetCostMixedAgentPricingAndUnclippedEmptyDailyRollup() throws {
        let payload = try fixturePayload()
        let dayRow = payload.unified.daily[11]
        let firstAgent = try XCTUnwrap(dayRow.agents.first)

        // #1: Agent-filtered Today preserves full global day cost for Daily Budget
        var filteredToday = DashboardFilter()
        filteredToday.timeRange = .today
        filteredToday.agent = firstAgent.agent
        filteredToday.dailyBudget = 30
        let filteredSnap = DashboardProjector.project(payload: payload, filter: filteredToday, now: fixedNow, calendar: utc)
        XCTAssertEqual(try XCTUnwrap(filteredSnap.unfilteredDayResolvedCost), try XCTUnwrap(dayRow.totalCost), accuracy: 1e-9)
        XCTAssertGreaterThan(try XCTUnwrap(filteredSnap.unfilteredDayResolvedCost), try XCTUnwrap(filteredSnap.resolvedTotalCost))

        // #2: Unpriced agent slice resolves to nil cost & costShare (never $0.00 or >100% mixed share)
        var mixed = payload
        var todayMixed = mixed.unified.daily[11]
        XCTAssertGreaterThanOrEqual(todayMixed.agents.count, 2)
        todayMixed.agents = Array(todayMixed.agents.prefix(2))
        todayMixed.agents[0].totalCost = 10
        todayMixed.agents[0].modelBreakdowns = todayMixed.agents[0].modelBreakdowns.map { row in
            var copy = row
            copy.missingPricing = false
            copy.storedCost = nil
            copy.cost = 10
            return copy
        }
        todayMixed.agents[1].totalCost = 0
        todayMixed.agents[1].modelBreakdowns = todayMixed.agents[1].modelBreakdowns.map { row in
            var copy = row
            copy.missingPricing = true
            copy.storedCost = nil
            copy.cost = 0
            return copy
        }
        mixed.unified.daily[11] = todayMixed
        var todayAll = DashboardFilter()
        todayAll.timeRange = .today
        let mixedSnap = DashboardProjector.project(payload: mixed, filter: todayAll, now: fixedNow, calendar: utc)
        let pricedAgent = try XCTUnwrap(mixedSnap.agentBreakdown.first { $0.id == todayMixed.agents[0].agent })
        let unpricedAgent = try XCTUnwrap(mixedSnap.agentBreakdown.first { $0.id == todayMixed.agents[1].agent })
        XCTAssertEqual(try XCTUnwrap(pricedAgent.resolvedCost), 10, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(pricedAgent.costShare), 1.0, accuracy: 1e-9)
        XCTAssertNil(unpricedAgent.resolvedCost)
        XCTAssertNil(unpricedAgent.costShare)
        let totalCostShare = mixedSnap.agentBreakdown.reduce(0.0) { $0 + ($1.costShare ?? 0) }
        XCTAssertEqual(totalCostShare, 1.0, accuracy: 1e-9)

        // #4: When daily is empty, inspectPeriod keeps unclipped calendar interval for raw monthly rollup
        var noDaily = payload
        noDaily.unified.daily = []
        let dec1 = try XCTUnwrap(utc.date(from: DateComponents(year: 2026, month: 12, day: 1)))
        let dec12 = try XCTUnwrap(utc.date(from: DateComponents(year: 2026, month: 12, day: 12)))
        let fullMonth = try XCTUnwrap(utc.dateInterval(of: .month, for: dec1))
        let monthly = try XCTUnwrap(
            DashboardProjector.inspectPeriod(
                payload: noDaily, bucketDate: dec1, unit: .monthly,
                filter: DashboardFilter(), clipRange: dec1..<dec12, now: fixedNow, calendar: utc)
        )
        XCTAssertEqual(monthly.range, fullMonth.start..<fullMonth.end)
    }
}
