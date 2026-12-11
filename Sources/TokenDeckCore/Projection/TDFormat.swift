import Foundation

public enum TDFormat {
    private static let locale = Locale(identifier: "en_US")
    public static func currency(_ value: Double) -> String { value.formatted(.currency(code: "USD").locale(locale)) }
    public static func tokens(_ count: Int) -> String {
        for (scale, suffix) in [(1_000_000_000, "B"), (1_000_000, "M"), (1_000, "K")] where count.magnitude >= scale {
            let value = Double(count) / Double(scale)
            return value.formatted(.number.locale(locale).precision(.fractionLength(0...(abs(value) < 100 ? 1 : 0)))) + suffix
        }
        return String(count)
    }
    public static func percent(_ percent: Double) -> String { String(format: "%.1f%%", locale: locale, percent) }
    public static func duration(minutes: Int) -> String { minutes < 60 ? "\(minutes)m" : "\(minutes / 60)h \(minutes % 60)m" }
    public static func age(since date: Date, now: Date) -> String {
        let seconds = Int(now.timeIntervalSince(date))
        if seconds < 1 { return "Just now" }
        if seconds < 60 { return "\(seconds)s ago" }
        if seconds < 3600 { return "\(seconds / 60)m ago" }
        return "\(seconds / 3600)h ago"
    }
}
