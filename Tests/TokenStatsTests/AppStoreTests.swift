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
}
