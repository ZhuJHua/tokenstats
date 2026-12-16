import Foundation

public enum TimeRange: Hashable, Codable, Sendable {
    case today, last7d, last30d, thisMonth, allTime
    /// Local calendar dates, including start and excluding end.
    case custom(start: Date, end: Date)
}
