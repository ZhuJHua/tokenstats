import Foundation
import TokenStatsCore

extension Locale {
    func money(_ value: Double?) -> String { value.map { TDFormat.currency($0, locale: self) } ?? "—" }
    func text(_ key: String) -> String { L10n.string(key, locale: self) }
    func format(_ key: String, _ arguments: CVarArg...) -> String {
        String(format: text(key), locale: self, arguments: arguments)
    }
    func activeDays(_ count: Int) -> String {
        switch count {
        case 0: text("No active days")
        case 1: text("1 active day")
        default: format("%d active days", count)
        }
    }
    func activeAgents(_ count: Int) -> String {
        switch count {
        case 0: text("No active agents")
        case 1: text("Across 1 active agent")
        default: format("Across %d active agents", count)
        }
    }
    func sessionCount(_ count: Int) -> String {
        count == 1 ? text("1 session") : format("%d sessions", count)
    }
    func signedPercent(_ value: Double) -> String {
        (value > 0 ? "+" : "") + TDFormat.percent(value)
    }
}
