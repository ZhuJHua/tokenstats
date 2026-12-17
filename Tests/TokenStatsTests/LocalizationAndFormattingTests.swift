import Foundation
import XCTest

@testable import TokenStatsCore

final class LocalizationAndFormattingTests: XCTestCase {
    private let en = Locale(identifier: "en"), zh = Locale(identifier: "zh-Hans")
    private var calendar: Calendar { DashboardProjector.calendar(timeZone: TimeZone(secondsFromGMT: 0)!) }
    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    func testLocalizationResources() throws {
        func translations(_ locale: Locale) throws -> [String: String] {
            let url = try XCTUnwrap(
                L10n.bundle(for: locale).url(forResource: "Localizable", withExtension: "strings"))
            let values = try XCTUnwrap(
                try PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil)
                    as? [String: String])
            XCTAssertFalse(values.isEmpty)
            for (key, value) in values {
                XCTAssertFalse(value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, key)
                XCTAssertEqual(L10n.string(key, locale: locale), value, key)
            }
            return values
        }
        let english = try translations(en)
        let chinese = try translations(zh)
        XCTAssertEqual(Set(english.keys), Set(chinese.keys))

        func specifiers(_ text: String) -> [String] {
            let regex = try! NSRegularExpression(pattern: "%(?:\\d+\\$)?[@df]")
            let ns = text as NSString
            return regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
                .map { ns.substring(with: $0.range) }
        }
        for key in english.keys {
            XCTAssertEqual(specifiers(english[key]!), specifiers(chinese[key]!), "Format specifier mismatch for key: \(key)")
        }
        let redesignKeys = [
            "vs. yesterday %@", "vs. prior day %@", "Yesterday %@", "Prior day %@", "No prior day",
            "No usage yet today", "No tokens recorded", "Budget %@ · %@ left", "Over %@ budget by %@",
            "7-day average", "vs. 7D avg %@", "Active sessions", "Last %@", "No sessions yet",
            "1 session", "%d sessions", "7-day context", "Today's mix", "Day breakdown", "By agent",
            "Active projects", "Filter by %@", "Clear agent filter", "No usage recorded today yet.",
            "No usage recorded on this day.", "View yesterday", "Yesterday", "Previous day", "Next day",
            "Switch to 7D", "Recent 7-day ledger", "Day details", "Week details", "Month details",
            "Focus this day", "Focus this week", "Focus this month", "View sessions", "View all %d models",
            "Copy session ID", "Session totals reflect full session lifetime.", "7-day trend",
            "Daily budget · %@", "Over daily budget · %@",
        ]
        for key in redesignKeys {
            XCTAssertNotNil(english[key], "Missing en key: \(key)")
            XCTAssertNotNil(chinese[key], "Missing zh-Hans key: \(key)")
        }
        XCTAssertEqual(MenuBarLabelStyle.allCases.map { english[$0.localizationKey] },
                       ["Icon only", "Today's cost", "Today's tokens", "Cache hit rate", "Cost & tokens",
                        "Tokens & cache hit", "Cost & cache hit"])
        XCTAssertEqual(MenuBarLabelStyle.allCases.map { chinese[$0.localizationKey] },
                       ["仅图标", "今日费用", "今日 Token", "缓存命中率", "费用与 Token", "Token 与缓存命中率", "费用与缓存命中率"])
        XCTAssertEqual(chinese["Unpriced"], "未定价")
        XCTAssertEqual(chinese["Unpriced models · Refresh pricing"], "含未定价模型 · 刷新价格表")
        XCTAssertEqual(english["sidebar.workspace"], "Workspace")
        XCTAssertEqual(chinese["sidebar.workspace"], "工作区")
        XCTAssertEqual(L10n.agentSummary(count: 4, singleName: nil, locale: zh), "4 个代理")
        XCTAssertEqual(L10n.modelDisplayName("Other", locale: zh), "其他")
        XCTAssertEqual(L10n.modelDisplayName("gpt-5", locale: zh), "gpt-5")
    }

    func testSystemLanguageResolution() {
        XCTAssertEqual(AppLanguage.resolveSystemCode(preferredLanguages: ["zh-Hans-CN", "en-US"]), "zh-Hans")
        XCTAssertEqual(AppLanguage.resolveSystemCode(preferredLanguages: ["fr-FR", "zh-Hans-CN"]), "zh-Hans")
        XCTAssertEqual(AppLanguage.resolveSystemCode(preferredLanguages: ["en-US", "zh-Hans-CN"]), "en")
        XCTAssertEqual(AppLanguage.resolveSystemCode(preferredLanguages: ["de-DE", "ja-JP"]), "en")
        XCTAssertEqual(AppLanguage.resolveSystemCode(preferredLanguages: ["zh-Hant-TW", "en-US"]), "en")
    }

    func testDatesAndNumbers() {
        let start = date(2026, 12, 5)
        let end = date(2026, 12, 12)
        for (locale, short, month, full, range, weekday) in [
            (en, "Dec 5", "Dec 2026", "Dec 5, 2026", "Dec 5 – Dec 11, 2026", "Sat"),
            (zh, "12月5日", "2026年12月", "2026年12月5日", "2026年12月5日 – 12月11日", "周六"),
        ] {
            XCTAssertEqual(TDFormat.shortDate(start, locale: locale, calendar: calendar), short)
            XCTAssertEqual(TDFormat.monthYear(start, locale: locale, calendar: calendar), month)
            XCTAssertEqual(TDFormat.fullDate(start, locale: locale, calendar: calendar), full)
            XCTAssertEqual(TDFormat.dateRange(start..<end, locale: locale, calendar: calendar), range)
            XCTAssertEqual(TDFormat.dateRange(start..<date(2026, 12, 6), locale: locale, calendar: calendar), full)
            XCTAssertEqual(TDFormat.shortWeekday(start, locale: locale, calendar: calendar), weekday)
            XCTAssertFalse(TDFormat.shortTime(start, locale: locale, calendar: calendar).isEmpty)
            XCTAssertEqual(TDFormat.currency(1604.54, locale: locale), "$1,604.54")
            XCTAssertEqual(
                [0, 250, 1500, 2000].map { TDFormat.axisCurrency($0, locale: locale) },
                ["$0", "$250", "$1.5K", "$2K"])
        }
        XCTAssertEqual(TDFormat.duration(minutes: 108, locale: en), "1h 48m")
        XCTAssertEqual(TDFormat.duration(minutes: 108, locale: zh), "1小时48分")
        XCTAssertEqual(TDFormat.duration(minutes: 48, locale: zh), "48分钟")
        XCTAssertEqual(TDFormat.duration(minutes: 120, locale: zh), "2小时")
        for (seconds, english, chinese) in [
            (0, "Just now", "刚刚"), (2, "2s ago", "2秒前"), (180, "3m ago", "3分钟前"), (3600, "1h ago", "1小时前"),
        ] {
            XCTAssertEqual(
                TDFormat.age(since: start, now: start.addingTimeInterval(Double(seconds)), locale: en), english)
            XCTAssertEqual(
                TDFormat.age(since: start, now: start.addingTimeInterval(Double(seconds)), locale: zh), chinese)
        }
    }

    func testHeatmapLabels() {
        for locale in [en, zh] {
            var cal = calendar
            cal.locale = locale
            for anchor in [date(2026, 12, 11), date(2027, 1, 1), date(2026, 3, 1), date(2026, 9, 2)] {
                let heatmap = CalendarHeatmapBuilder.build(daily: [:], now: anchor, calendar: cal)
                let labels = CalendarHeatmapBuilder.monthLabels(for: heatmap.weeks, calendar: cal, locale: locale)
                XCTAssertEqual(labels, heatmap.monthLabels)
                let indices = labels.keys.sorted()
                XCTAssertGreaterThan(indices.count, 2)
                for (a, b) in zip(indices, indices.dropFirst()) { XCTAssertGreaterThanOrEqual(b - a, 3) }
                for label in labels.values {
                    XCTAssertTrue(locale == zh ? label.contains("月") : cal.shortMonthSymbols.contains(label))
                }
                if anchor == date(2026, 12, 11) {
                    XCTAssertTrue(labels.values.contains(locale == zh ? "9月" : "Sep"))
                }
            }
            XCTAssertEqual(
                CalendarHeatmapBuilder.weekdayLabels(calendar: cal, locale: locale),
                locale == zh ? ["周一", "", "周三", "", "周五", "", ""] : ["Mon", "", "Wed", "", "Fri", "", ""])
        }
    }
}
