import XCTest
@testable import TokenStats
import TokenStatsCore

@MainActor final class AppStoreTests: XCTestCase {
    func testFailedSnapshotWriteRetriesUntilSavedThenSkipsUnchanged() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let blocked = directory.appending(path: "cache")
        try Data().write(to: blocked)
        let cache = SnapshotDiskCache(directory: blocked)
        let store = AppStore(cache: cache)
        store.filter.costMode = .hide // Keep fixture-only tests independent of automatic pricing sync.
        let payload = try fixturePayload()
        await store.applyRefresh(.updated(payload, contentDigest: "digest"))
        XCTAssertEqual(store.banner, "Could not save the usage cache")
        await store.applyRefresh(.unchanged(fetchedAt: fixedNow))
        XCTAssertEqual(store.banner, "Could not save the usage cache")
        try FileManager.default.removeItem(at: blocked)
        await store.applyRefresh(.unchanged(fetchedAt: fixedNow))
        XCTAssertNil(store.banner)
        XCTAssertNil(store.bannerDetail)
        let saved = await cache.load()
        XCTAssertEqual(saved?.payload, payload)
        XCTAssertEqual(saved?.contentDigest, "digest")
        await store.applyRefresh(.unchanged(fetchedAt: fixedNow.addingTimeInterval(60)))
        let unchanged = await cache.load()
        XCTAssertEqual(unchanged?.savedAt, saved?.savedAt)
    }

    func testBudgetParsingAndCentNormalization() {
        let en = Locale(identifier: "en_US")
        let de = Locale(identifier: "de_DE")
        XCTAssertEqual(SettingsView.parseBudget("  $ 1,234.567\n", locale: en), 1234.57)
        XCTAssertEqual(SettingsView.parseBudget("1.234,56", locale: de), 1234.56)
        XCTAssertEqual(SettingsView.parseBudget("12.34", locale: de), 12.34)
        XCTAssertEqual(SettingsView.parseBudget("0.004", locale: en), 0)
        XCTAssertEqual(SettingsView.parseBudget("0.005", locale: en), 0.01)
        for invalid in ["", "$", "$-0.01", "-0.004", "NaN", "inf", "1e308", "12abc", "$$12"] {
            XCTAssertNil(SettingsView.parseBudget(invalid, locale: en), invalid)
        }
    }

    func testAtomicNavigationHelpersAndInspectorToggling() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = AppStore(cache: SnapshotDiskCache(directory: directory))
        store.filter.costMode = .hide
        let payload = try fixturePayload()
        await store.applyRefresh(.updated(payload, contentDigest: "nav-digest"))
        // Wait briefly for detached projection to land on MainActor.
        for _ in 0..<50 where store.snapshot == nil {
            try await Task.sleep(for: .milliseconds(10))
        }
        let snap = try XCTUnwrap(store.snapshot)

        // Inspect period & toggle off
        let sampleDay = try XCTUnwrap(snap.contextBuckets.last?.date)
        store.inspectPeriod(date: sampleDay, unit: .daily)
        if case .period(let p) = store.inspection {
            XCTAssertEqual(p.unit, .daily)
            XCTAssertEqual(store.inspectedPeriodDate, p.date)
            // Focus this day closes inspector and updates filter
            store.focusPeriod(p)
            XCTAssertNil(store.inspection)
        } else {
            XCTFail("Expected period inspection")
        }

        store.inspectPeriod(date: sampleDay, unit: .daily)
        XCTAssertNotNil(store.inspectedPeriodDate)
        store.inspectPeriod(date: sampleDay, unit: .daily)
        XCTAssertNil(store.inspection)

        // openFromPopover preserves model inspection without didSet race
        store.filter.timeRange = .allTime
        for _ in 0..<50 where store.snapshot?.models.isEmpty ?? true {
            try await Task.sleep(for: .milliseconds(10))
        }
        let model = try XCTUnwrap(store.snapshot?.models.first)
        store.openFromPopover(range: .last30d, page: .models, model: model)
        XCTAssertEqual(store.filter.timeRange, .last30d)
        XCTAssertEqual(store.page, .models)
        if case .model(let inspected, let context) = store.inspection {
            XCTAssertEqual(inspected.name, model.name)
            XCTAssertNil(context)
        } else {
            XCTFail("openFromPopover must preserve model inspection after filter/page mutation")
        }

        // jumpToSessions resets showProjects, applies search, switches page
        store.showProjects = true
        store.jumpToSessions(range: snap.range, search: "claude")
        XCTAssertFalse(store.showProjects)
        XCTAssertEqual(store.page, .sessions)
        XCTAssertEqual(store.filter.sessionSearch, "claude")
        XCTAssertNil(store.inspection)
    }

    func testReviewRegressionsSteppingRefreshReconciliationAndAgentToggle() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = AppStore(cache: SnapshotDiskCache(directory: directory))
        store.filter.costMode = .hide
        let payload = try fixturePayload()
        let cal = DashboardProjector.calendar()
        let today = cal.startOfDay(for: fixedNow)

        // #5: Rapid consecutive stepDay calls step twice even before async projection lands
        store.filter.timeRange = .today
        store.stepDay(by: -1, now: fixedNow, calendar: cal)
        store.stepDay(by: -1, now: fixedNow, calendar: cal)
        let twoDaysAgo = try XCTUnwrap(cal.date(byAdding: .day, value: -2, to: today))
        let oneDayAgo = try XCTUnwrap(cal.date(byAdding: .day, value: -1, to: today))
        XCTAssertEqual(store.filter.timeRange, .custom(start: twoDaysAgo, end: oneDayAgo))

        // #2: focusPeriod clamps future upper bound to tomorrow
        let futureUpper = try XCTUnwrap(cal.date(byAdding: .day, value: 5, to: today))
        let tomorrow = try XCTUnwrap(cal.date(byAdding: .day, value: 1, to: today))
        let futurePeriod = try XCTUnwrap(
            DashboardProjector.inspectPeriod(
                payload: payload, bucketDate: today, unit: .weekly, filter: store.filter, now: fixedNow, calendar: cal)
        )
        XCTAssertGreaterThan(futureUpper, tomorrow)
        store.focusPeriod(futurePeriod, now: fixedNow, calendar: cal)
        if case .custom(_, let end) = store.filter.timeRange {
            XCTAssertLessThanOrEqual(end, tomorrow)
        } else {
            XCTAssertEqual(store.filter.timeRange, .today)
        }

        // Load fixture on allTime
        store.filter.timeRange = .allTime
        await store.applyRefresh(.updated(payload, contentDigest: "reg-1"))
        for _ in 0..<50 where store.snapshot == nil {
            try await Task.sleep(for: .milliseconds(10))
        }
        let allSnap = try XCTUnwrap(store.snapshot)

        // #6: Inspecting an overview project while showProjects == false survives refresh
        store.showProjects = false
        let project = try XCTUnwrap(allSnap.overviewProjects.first)
        let projectRow = RecordRow(
            record: project, id: RecordRow.ID(agent: project.agent, session: project.id, occurrence: 0))
        store.inspection = .record(projectRow)
        await store.applyRefresh(.updated(payload, contentDigest: "reg-2"))
        try await Task.sleep(for: .milliseconds(50))
        if case .record(let kept) = store.inspection {
            XCTAssertEqual(kept.id, projectRow.id)
        } else {
            XCTFail("Overview project inspection must survive refresh when showProjects == false")
        }

        // #9: Grouped ledger clicks distinguish agents on same date and toggle properly
        let sampleDate = try XCTUnwrap(allSnap.ledger.last?.date)
        let agents = Array(allSnap.ledger.last?.byAgent.keys.sorted() ?? [])
        XCTAssertGreaterThanOrEqual(agents.count, 2)
        store.inspectPeriod(date: sampleDate, unit: .daily, agent: agents[0])
        if case .period(let p0) = store.inspection {
            XCTAssertEqual(p0.agent, agents[0])
        } else {
            XCTFail("Expected agent-0 period inspection")
        }
        store.inspectPeriod(date: sampleDate, unit: .daily, agent: agents[1])
        if case .period(let p1) = store.inspection {
            XCTAssertEqual(p1.agent, agents[1])
        } else {
            XCTFail("Clicking a second agent on same date must switch, not close")
        }
        store.inspectPeriod(date: sampleDate, unit: .daily, agent: agents[1])
        XCTAssertNil(store.inspection)

        // #1: Period-to-model drill-down retains originating context across refresh
        store.inspectPeriod(date: sampleDate, unit: .daily, agent: agents[0])
        guard case .period(let inspectedPeriod) = store.inspection,
              let periodModel = inspectedPeriod.models.first
        else {
            return XCTFail("Expected period with models")
        }
        let ctx = ModelInspectionContext(
            range: inspectedPeriod.range, unit: inspectedPeriod.unit, date: inspectedPeriod.date,
            clipRange: inspectedPeriod.clipRange, agent: inspectedPeriod.agent)
        store.inspection = .model(periodModel, context: ctx)
        await store.applyRefresh(.updated(payload, contentDigest: "reg-3"))
        try await Task.sleep(for: .milliseconds(50))
        if case .model(let refreshedModel, let refreshedCtx) = store.inspection {
            XCTAssertEqual(refreshedModel.name, periodModel.name)
            XCTAssertEqual(refreshedCtx, ctx)
        } else {
            XCTFail("Period-to-model drill-down must keep originating context across refresh")
        }

        // #4: Opening a .period inspection while project() is in flight is NOT wiped
        store.inspection = nil
        await store.applyRefresh(.updated(payload, contentDigest: "reg-4"))
        store.inspectPeriod(date: sampleDate, unit: .daily)
        try await Task.sleep(for: .milliseconds(80))
        if case .period(let survived) = store.inspection {
            XCTAssertEqual(survived.date, Granularity.daily.periodStart(sampleDate, calendar: cal))
        } else {
            XCTFail("In-flight project() must not wipe newer .period inspection")
        }

        // #3: Refreshing a dashboard-clipped weekly inspection updates clipRange to live main.range
        let staleStart = try XCTUnwrap(cal.date(byAdding: .day, value: -1, to: allSnap.range.lowerBound))
        let staleClip = staleStart..<allSnap.range.upperBound
        store.inspectPeriod(date: sampleDate, unit: .weekly, clipRange: staleClip)
        if case .period(let stalePeriod) = store.inspection {
            XCTAssertEqual(stalePeriod.clipRange, staleClip)
        } else {
            XCTFail("Expected clipped weekly period")
        }
        await store.applyRefresh(.updated(payload, contentDigest: "reg-5"))
        try await Task.sleep(for: .milliseconds(80))
        if case .period(let reclipped) = store.inspection {
            XCTAssertEqual(reclipped.clipRange, store.snapshot?.range)
        } else {
            XCTFail("Expected weekly inspection to re-clip against new main.range")
        }

        // #5: isSingleDayFilter disables on multi-day presets and enables on .today / day-1 single-day snapshot
        store.filter.timeRange = .last7d
        XCTAssertFalse(store.isSingleDayFilter)
        store.filter.timeRange = .today
        XCTAssertTrue(store.isSingleDayFilter)
        XCTAssertTrue(store.isTodayFilter)
    }
}
