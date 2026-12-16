import Foundation

public enum MenuBarLabelFormatter {
    public static func format(
        style: MenuBarLabelStyle, snapshot: DashboardSnapshot?, costVisible: Bool, locale: Locale
    ) -> String {
        guard style != .iconOnly, let snapshot else { return "" }
        return format(style: style, today: snapshot.popover.today, resolvedTodayCost: snapshot.popover.resolvedTodayCost,
                      costVisible: costVisible && snapshot.costVisible, locale: locale)
    }

    public static func format(
        style: MenuBarLabelStyle, today: UsageAmount, resolvedTodayCost: Double?, costVisible: Bool, locale: Locale
    ) -> String {
        var cost: String { resolvedTodayCost.map { TDFormat.currency($0, locale: locale) } ?? "—" }
        var tokens: String { TDFormat.tokens(today.totalTokens) }
        var cache: String {
            guard today.totalTokens > 0, today.input + today.cacheRead + today.cacheWrite > 0 else { return "—" }
            return TDFormat.percent(today.cacheHitPercent)
        }
        switch style {
        case .iconOnly: return ""
        case .todayCost: return costVisible ? cost : tokens
        case .todayTokens: return tokens
        case .cacheHit: return cache
        case .costAndTokens: return costVisible ? "\(cost) · \(tokens)" : tokens
        case .tokensAndCache: return "\(tokens) · \(cache)"
        case .costAndCache: return "\(costVisible ? cost : tokens) · \(cache)"
        }
    }

    package static let sample = UsageAmount(input: 1_240_000, output: 2_300_000, cacheRead: 38_760_000,
                                            totalTokens: 42_300_000, cost: 70.74)
}
