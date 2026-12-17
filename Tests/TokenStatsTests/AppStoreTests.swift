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
        if case .model(let inspected) = store.inspection {
            XCTAssertEqual(inspected.name, model.name)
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
}
