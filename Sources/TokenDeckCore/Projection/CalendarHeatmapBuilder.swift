import Foundation

public enum CalendarHeatmapBuilder {
    static func level(_ tokens: Int, peak: Int) -> Int {
        guard tokens > 0 else { return 0 }
        return min(4, Int(ceil(4 * Double(tokens) / Double(max(1, peak)))))
    }
    static func build(daily: [Date: UsageBucket], blocks: [BlockSummary], now: Date, calendar: Calendar) -> Heatmap {
        let currentWeek = calendar.dateInterval(of: .weekOfYear, for: now)!.start
        let start = calendar.date(byAdding: .day, value: -105, to: currentWeek)!
        let end = calendar.date(byAdding: .day, value: 7, to: currentWeek)!
        let peak = daily.lazy.filter { (start..<end).contains($0.key) }.map(\.value.usage.totalTokens).max() ?? 0
        var labels: [Int: String] = [:], weeks: [[ActivityCell]] = [], previousMonth = 0
        var date = start
        for week in 0..<16 {
            var cells: [ActivityCell] = []
            for _ in 0..<7 {
                let month = calendar.component(.month, from: date)
                if month != previousMonth { labels[week] = calendar.shortMonthSymbols[month - 1]; previousMonth = month }
                let amount = daily[date]?.usage
                let tokens = amount?.totalTokens ?? 0
                cells.append(.init(date: date, tokens: tokens, cost: amount?.cost, intensity: level(tokens, peak: peak)))
                date = calendar.date(byAdding: .day, value: 1, to: date)!
            }
            weeks.append(cells)
        }
        let recent = blocks.filter { !$0.isGap }.prefix(32)
        let maxBlock = recent.map(\.totalTokens).max() ?? 0
        return .init(weeks: weeks, monthLabels: labels, blocks: recent.reversed().map {
            .init(date: $0.start, tokens: $0.totalTokens, cost: $0.cost, intensity: level($0.totalTokens, peak: maxBlock))
        })
    }
}
