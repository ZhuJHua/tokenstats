import Foundation

public enum CalendarHeatmapBuilder {
    static func level(_ tokens: Int, peak: Int) -> Int {
        guard tokens > 0 else { return 0 }
        return min(4, Int(ceil(4 * Double(tokens) / Double(max(1, peak)))))
    }
    static func build(daily: [Date: UsageBucket], blocks: [BlockSummary], now: Date, calendar: Calendar) -> Heatmap
    {
        let currentWeek = calendar.dateInterval(of: .weekOfYear, for: now)!.start
        let start = calendar.date(byAdding: .day, value: -105, to: currentWeek)!
        let end = calendar.date(byAdding: .day, value: 7, to: currentWeek)!
        let peak = daily.lazy.filter { (start..<end).contains($0.key) }.map(\.value.usage.totalTokens).max() ?? 0
        var weeks: [[ActivityCell]] = []
        var date = start
        for _ in 0..<16 {
            var cells: [ActivityCell] = []
            for _ in 0..<7 {
                let amount = daily[date]?.usage
                let tokens = amount?.totalTokens ?? 0
                cells.append(
                    .init(date: date, tokens: tokens, cost: amount?.cost, intensity: level(tokens, peak: peak)))
                date = calendar.date(byAdding: .day, value: 1, to: date)!
            }
            weeks.append(cells)
        }
        let recent = blocks.filter { !$0.isGap }.prefix(32)
        let maxBlock = recent.map(\.totalTokens).max() ?? 0
        return .init(
            weeks: weeks,
            monthLabels: monthLabels(
                for: weeks, calendar: calendar, locale: calendar.locale ?? Locale(identifier: "en_US_POSIX")),
            blocks: recent.reversed().map {
                .init(
                    date: $0.start, tokens: $0.totalTokens, cost: $0.cost,
                    intensity: level($0.totalTokens, peak: maxBlock))
            })
    }
    public static func monthLabels(
        for weeks: [[ActivityCell]], calendar: Calendar, locale: Locale, minColumnSpacing: Int = 3
    ) -> [Int: String] {
        var localized = calendar
        localized.locale = locale
        var previous: Int?
        var accepted: [(Int, Date)] = []
        for (index, week) in weeks.enumerated() {
            for cell in week {
                let month = calendar.component(.month, from: cell.date)
                guard month != previous else { continue }
                previous = month
                if let last = accepted.last, index - last.0 < max(1, minColumnSpacing) {
                    guard last.0 == 0 else { continue }
                    accepted.removeLast()
                }
                accepted.append((index, cell.date))
            }
        }
        return Dictionary(
            uniqueKeysWithValues: accepted.map {
                ($0.0, localized.shortMonthSymbols[calendar.component(.month, from: $0.1) - 1])
            })
    }
    public static func weekdayLabels(calendar: Calendar, locale: Locale) -> [String] {
        var localized = calendar
        localized.locale = locale
        return (0..<7).map { index in
            [0, 2, 4].contains(index) ? localized.shortWeekdaySymbols[(calendar.firstWeekday - 1 + index) % 7] : ""
        }
    }
}
