import Foundation

public enum TimeRange: Hashable, Codable, Sendable {
    case today, last7d, last30d, thisMonth, allTime
    /// Local calendar dates, including start and excluding end.
    case custom(start: Date, end: Date)

    public static func yesterday(now: Date = .now, calendar: Calendar = DashboardProjector.calendar()) -> TimeRange {
        let today = calendar.startOfDay(for: now)
        let prev = calendar.date(byAdding: .day, value: -1, to: today)!
        return .custom(start: prev, end: today)
    }

    public static func steppedSingleDay(
        from range: Range<Date>, by offset: Int, now: Date = .now,
        calendar: Calendar = DashboardProjector.calendar()
    ) -> TimeRange? {
        let days = calendar.dateComponents([.day], from: range.lowerBound, to: range.upperBound).day ?? 0
        guard days == 1 else { return nil }
        let today = calendar.startOfDay(for: now)
        let base = calendar.startOfDay(for: range.lowerBound)
        guard let candidate = calendar.date(byAdding: .day, value: offset, to: base) else { return nil }
        let target = calendar.startOfDay(for: candidate)
        if target >= today { return .today }
        guard let end = calendar.date(byAdding: .day, value: 1, to: target) else { return nil }
        return .custom(start: target, end: end)
    }
}
