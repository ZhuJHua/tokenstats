import Charts
import SwiftUI
import TokenDeckCore

extension Granularity {
    var label: String {
        switch self {
        case .daily: "Daily"
        case .weekly: "Weekly"
        case .monthly: "Monthly"
        }
    }
    func date(_ date: Date, locale: Locale) -> String {
        self == .monthly ? TDFormat.monthYear(date, locale: locale) : TDFormat.fullDate(date, locale: locale)
    }
}

struct UsageChart: View {
    let rows: [UsageBucket]
    let unit: Granularity
    let costs: Bool
    let snapshot: DashboardSnapshot
    @State private var tokens = false
    @Environment(\.locale) private var locale
    private var money: Bool { costs && !tokens }
    private var color: Color { money ? TDColor.iris : TDColor.jade }
    private func amount(_ row: UsageBucket) -> Double? {
        money ? row.usage.cost : Double(row.usage.totalTokens)
    }
    private func format(_ value: Double) -> String {
        money
            ? TDFormat.axisCurrency(value, locale: locale)
            : TDFormat.tokens(Int(exactly: value.rounded()) ?? Int.max)
    }
    var body: some View {
        let values = rows.compactMap(amount)
        let budget = unit == .daily && money ? snapshot.dailyBudget.flatMap { $0 > 0 ? $0 : nil } : nil
        let average =
            unit == .daily
            ? (money ? snapshot.trendAverage : snapshot.dailyAvgTokens)
            : values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Heading(money ? "Cost trend" : "Token trend", "waveform.path.ecg")
                Spacer()
                if costs {
                    Segments(options: [(false, "Cost"), (true, "Tokens")], selection: $tokens, title: "Chart mode")
                }
            }
            if values.isEmpty {
                EmptyState()
            } else {
                HStack(spacing: 14) {
                    Text(locale.text(unit.label)).foregroundStyle(TDColor.sub)
                    if let average {
                        Label(locale.format("Mean %@", format(average)), systemImage: "minus").foregroundStyle(
                            color)
                    }
                    if let budget {
                        Label(locale.text("Budget") + " " + format(budget), systemImage: "line.diagonal")
                            .foregroundStyle(TDColor.ember)
                    }
                }.font(.callout.weight(.medium))
                PeriodPlot(rows: rows, unit: unit, money: money, color: color, average: average, budget: budget)
            }
        }.frame(maxHeight: .infinity, alignment: .topLeading).panel()
    }
}

// Use a continuous calendar scale so missing days retain their space.
private struct PeriodPlot: View {
    let rows: [UsageBucket]
    let unit: Granularity
    let money: Bool
    let color: Color
    let average: Double?
    let budget: Double?
    @Environment(\.locale) private var locale
    @State private var hover: Date?
    private var component: Calendar.Component {
        switch unit {
        case .daily: .day
        case .weekly: .weekOfYear
        case .monthly: .month
        }
    }
    private func amount(_ row: UsageBucket) -> Double? {
        money ? row.usage.cost : Double(row.usage.totalTokens)
    }
    private var selected: UsageBucket? {
        guard let hover else { return nil }
        let cal = DashboardProjector.calendar()
        return rows.first { cal.isDate($0.date, equalTo: hover, toGranularity: component) }
    }
    var body: some View {
        let focus = selected
        VStack(spacing: 9) {
            Chart {
                ForEach(rows, id: \.date) { row in
                    if let value = amount(row) {
                        BarMark(
                            x: .value(
                                locale.text("Period"), row.date, unit: component,
                                calendar: DashboardProjector.calendar()),
                            y: .value(locale.text(money ? "Cost" : "Tokens"), value),
                            width: rows.count < 4 ? .fixed(44) : .ratio(0.66)
                        )
                        .foregroundStyle(
                            LinearGradient(
                                colors: [color, color.opacity(0.52)], startPoint: .top, endPoint: .bottom)
                        )
                        .cornerRadius(4)
                        .opacity(focus == nil || focus?.date == row.date ? 1 : 0.42)
                    }
                }
                if let average {
                    RuleMark(y: .value(locale.text("Mean"), average))
                        .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [3, 3])).foregroundStyle(color)
                }
                if let budget {
                    RuleMark(y: .value(locale.text("Budget"), budget))
                        .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [8, 4])).foregroundStyle(TDColor.ember)
                }
            }
            .chartXAxis {
                if unit == .daily, (4...7).contains(rows.count) {
                    AxisMarks(values: rows.map(\.date)) { tick in
                        AxisValueLabel(centered: true) {
                            if let date = tick.as(Date.self) {
                                Text(TDFormat.shortWeekday(date, locale: locale)).foregroundStyle(TDColor.sub)
                            }
                        }
                    }
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { tick in
                    AxisGridLine().foregroundStyle(TDColor.line)
                    AxisValueLabel {
                        if let value = tick.as(Double.self) {
                            Text(
                                money
                                    ? TDFormat.axisCurrency(value, locale: locale)
                                    : TDFormat.tokens(Int(exactly: value.rounded()) ?? Int.max)
                            )
                            .foregroundStyle(TDColor.sub)
                        }
                    }
                }
            }
            .chartOverlay { proxy in
                GeometryReader { geo in
                    Color.clear.contentShape(.rect).onContinuousHover { phase in
                        if case .active(let point) = phase, let frame = proxy.plotFrame, geo[frame].contains(point)
                        {
                            hover = proxy.value(atX: point.x - geo[frame].minX, as: Date.self)
                        } else {
                            hover = nil
                        }
                    }
                }
            }
            .frame(height: 172)
            HStack {
                if let focus {
                    Text(unit.date(focus.date, locale: locale))
                    Spacer()
                    Text(
                        money
                            ? locale.money(focus.usage.cost)
                            : locale.format("%@ tokens", TDFormat.tokens(focus.usage.totalTokens))
                    )
                    .bold().foregroundStyle(color)
                } else {
                    if let first = rows.first { Text(unit.date(first.date, locale: locale)) }
                    Spacer()
                    if rows.count > 1, let last = rows.last { Text(unit.date(last.date, locale: locale)) }
                }
            }.foregroundStyle(TDColor.sub).font(.caption)
        }
    }
}
