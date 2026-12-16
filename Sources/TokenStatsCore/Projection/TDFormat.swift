import Foundation

public enum TDFormat {
    private static let locale = Locale(identifier: "en_US")
    public static func currency(_ value: Double) -> String { currency(value, locale: locale) }
    public static func currency(_ value: Double, locale: Locale = Locale(identifier: "en_US")) -> String {
        (value.sign == .minus ? "-$" : "$")
            + abs(value).formatted(.number.locale(locale).precision(.fractionLength(2)))
    }
    public static func compactCurrency(_ value: Double, locale: Locale = Locale(identifier: "en_US")) -> String {
        for (scale, suffix) in [(1e9, "B"), (1e6, "M"), (1e3, "K")] where abs(value) >= scale {
            return "$" + (value / scale).formatted(.number.locale(locale).precision(.fractionLength(0...1)))
                + suffix
        }
        return "$" + value.formatted(.number.locale(locale).precision(.fractionLength(0...2)))
    }
    public static func axisCurrency(_ value: Double, locale: Locale = Locale(identifier: "en_US")) -> String {
        compactCurrency(value, locale: locale)
    }
    public static func tokens(_ count: Int) -> String {
        for (scale, suffix) in [(1_000_000_000, "B"), (1_000_000, "M"), (1_000, "K")]
        where count.magnitude >= scale {
            let value = Double(count) / Double(scale)
            return value.formatted(
                .number.locale(locale).precision(.fractionLength(0...(abs(value) < 100 ? 1 : 0)))) + suffix
        }
        return String(count)
    }
    public static func percent(_ percent: Double) -> String { String(format: "%.1f%%", locale: locale, percent) }
    public static func duration(minutes: Int) -> String {
        minutes < 60 ? "\(minutes)m" : "\(minutes / 60)h \(minutes % 60)m"
    }
    public static func age(since date: Date, now: Date) -> String {
        let seconds = Int(now.timeIntervalSince(date))
        if seconds < 1 { return "Just now" }
        if seconds < 60 { return "\(seconds)s ago" }
        if seconds < 3600 { return "\(seconds / 60)m ago" }
        return "\(seconds / 3600)h ago"
    }
}

extension TDFormat {
    private static func dateStyle(_ locale: Locale, _ calendar: Calendar) -> Date.FormatStyle {
        Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
    }
    public static func shortDate(_ date: Date, locale: Locale, calendar: Calendar = .current) -> String {
        date.formatted(dateStyle(locale, calendar).month(.abbreviated).day())
    }
    public static func monthYear(_ date: Date, locale: Locale, calendar: Calendar = .current) -> String {
        date.formatted(dateStyle(locale, calendar).month(.abbreviated).year())
    }
    public static func fullDate(_ date: Date, locale: Locale, calendar: Calendar = .current) -> String {
        date.formatted(dateStyle(locale, calendar).year().month(.abbreviated).day())
    }
    public static func shortTime(_ date: Date, locale: Locale, calendar: Calendar = .current) -> String {
        date.formatted(dateStyle(locale, calendar).hour().minute())
    }
    public static func shortWeekday(_ date: Date, locale: Locale, calendar: Calendar = .current) -> String {
        date.formatted(dateStyle(locale, calendar).weekday(.abbreviated))
    }
    public static func dateRange(_ range: Range<Date>, locale: Locale, calendar: Calendar = .current) -> String {
        guard !range.isEmpty else { return "—" }
        let start = range.lowerBound
        let end = range.upperBound.addingTimeInterval(-0.001)
        if calendar.isDate(start, inSameDayAs: end) { return fullDate(start, locale: locale, calendar: calendar) }
        let sameYear = calendar.isDate(start, equalTo: end, toGranularity: .year)
        let chinese = locale.identifier.hasPrefix("zh")
        let first =
            sameYear && !chinese
            ? shortDate(start, locale: locale, calendar: calendar)
            : fullDate(start, locale: locale, calendar: calendar)
        let last =
            sameYear && chinese
            ? shortDate(end, locale: locale, calendar: calendar)
            : fullDate(end, locale: locale, calendar: calendar)
        return first + " – " + last
    }
    public static func duration(minutes: Int, locale: Locale) -> String {
        if minutes < 60 { return L10n.format("%dm", locale: locale, minutes) }
        if minutes % 60 == 0 { return L10n.format("%dh", locale: locale, minutes / 60) }
        return L10n.format("%dh %dm", locale: locale, minutes / 60, minutes % 60)
    }
    public static func age(since date: Date, now: Date, locale: Locale) -> String {
        let seconds = Int(now.timeIntervalSince(date))
        if seconds < 1 { return L10n.string("Just now", locale: locale) }
        if seconds < 60 { return L10n.format("%ds ago", locale: locale, seconds) }
        if seconds < 3600 { return L10n.format("%dm ago", locale: locale, seconds / 60) }
        return L10n.format("%dh ago", locale: locale, seconds / 3600)
    }
}
