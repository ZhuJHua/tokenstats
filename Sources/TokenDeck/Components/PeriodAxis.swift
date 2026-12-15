import Charts
import SwiftUI
import TokenDeckCore

extension Granularity {
    var component: Calendar.Component {
        switch self {
        case .daily: .day
        case .weekly: .weekOfYear
        case .monthly: .month
        }
    }
    func date(_ date: Date, locale: Locale) -> String {
        self == .monthly ? TDFormat.monthYear(date, locale: locale) : TDFormat.fullDate(date, locale: locale)
    }
}

// Bars, ticks and pointer selection share the same calendar, including partial weeks and DST days.
struct PeriodAxis {
    let unit: Granularity
    let domain: ClosedRange<Date>
    let ticks: [Date]
    private let calendar = DashboardProjector.calendar()
    private let weekdays: Bool
    private let spansYears: Bool

    init(range: Range<Date>, unit: Granularity) {
        self.unit = unit
        let component = unit.component
        let first = calendar.dateInterval(of: component, for: range.lowerBound)?.start ?? range.lowerBound
        let last = max(first, range.upperBound.addingTimeInterval(-1))
        let finalPeriod = calendar.dateInterval(of: component, for: last)

        let end = finalPeriod?.end ?? range.upperBound
        domain = first...end
        let count = max(1, calendar.dateComponents([component], from: first, to: end).value(for: component) ?? 1)
        spansYears = !calendar.isDate(first, equalTo: end.addingTimeInterval(-1), toGranularity: .year)
        weekdays = unit == .daily && count <= 7 && !spansYears
        // Sample evenly across the whole range, even when a period has no rows.
        let limit = unit == .monthly ? 6 : (spansYears ? 4 : 9)
        let labels = weekdays ? count : min(count, limit)
        let cal = calendar
        ticks = (0..<labels).compactMap { index in
            let offset = (2 * index + 1) * count / (2 * labels)
            guard let start = cal.date(byAdding: component, value: offset, to: first),
                let period = cal.dateInterval(of: component, for: start)
            else { return nil }
            return period.start.addingTimeInterval(period.duration / 2)
        }
    }

    func periodStart(_ date: Date) -> Date {
        calendar.dateInterval(of: unit.component, for: date)?.start ?? date
    }

    func label(_ date: Date, locale: Locale) -> String {
        if weekdays { return TDFormat.shortWeekday(date, locale: locale) }
        if unit == .monthly { return TDFormat.monthYear(date, locale: locale) }
        if spansYears { return TDFormat.fullDate(periodStart(date), locale: locale) }
        return TDFormat.shortDate(periodStart(date), locale: locale)
    }

    func bar(at date: Date, plotWidth: CGFloat) -> DateInterval? {
        guard let period = calendar.dateInterval(of: unit.component, for: date) else { return nil }
        let width = min(
            period.duration * 0.59, domain.upperBound.timeIntervalSince(domain.lowerBound) * 48 / max(1, plotWidth)
        )
        return DateInterval(start: period.start.addingTimeInterval((period.duration - width) / 2), duration: width)
    }
}
