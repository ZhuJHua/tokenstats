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
    @State private var budgetOverride: Bool?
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
        let showBudget = budgetOverride ?? ((budget ?? 0) <= 2 * (values.max() ?? 0))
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
                        Button {
                            budgetOverride = !showBudget
                        } label: {
                            Label(
                                locale.text("Budget") + " " + format(budget),
                                systemImage: showBudget ? "checkmark.circle.fill" : "circle"
                            )
                            .foregroundStyle(showBudget ? TDColor.ember : TDColor.sub)
                            .padding(.horizontal, 7).padding(.vertical, 3)
                            .background(showBudget ? TDColor.ember.opacity(0.1) : TDColor.track, in: .capsule)
                        }.buttonStyle(.plain).help(locale.text("Show or hide the daily budget"))
                            .accessibilityAddTraits(showBudget ? .isSelected : [])
                    }
                }.font(.callout.weight(.medium))
                PeriodPlot(
                    rows: rows, axis: PeriodAxis(range: snapshot.range, unit: unit),
                    money: money, color: color, average: average, budget: showBudget ? budget : nil)
            }
        }.frame(maxHeight: .infinity, alignment: .topLeading).panel()
    }
}

// Bars, ticks and pointer selection share the same calendar, including partial weeks and DST days.
struct PeriodAxis {
    let unit: Granularity
    let domain: ClosedRange<Date>
    let ticks: [Date]
    private let calendar = DashboardProjector.calendar()
    private let weekdays: Bool
    let lastStart: Date

    init(range: Range<Date>, unit: Granularity) {
        self.unit = unit
        let component = unit.component
        let first = calendar.dateInterval(of: component, for: range.lowerBound)?.start ?? range.lowerBound
        let last = max(first, range.upperBound.addingTimeInterval(-1))
        let finalPeriod = calendar.dateInterval(of: component, for: last)
        lastStart = finalPeriod?.start ?? last
        let end = finalPeriod?.end ?? range.upperBound
        domain = first...end
        let count = max(1, calendar.dateComponents([component], from: first, to: end).value(for: component) ?? 1)
        weekdays = unit == .daily && count <= 7
        // Sample evenly across the whole range, even when a period has no rows.
        let labels = weekdays ? count : min(count, unit == .monthly ? 3 : 4)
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
        return TDFormat.shortDate(periodStart(date), locale: locale)
    }

    func bar(at date: Date) -> DateInterval? {
        guard let period = calendar.dateInterval(of: unit.component, for: date) else { return nil }
        let width = min(period.duration * 0.66, domain.upperBound.timeIntervalSince(domain.lowerBound) * 0.14)
        return DateInterval(start: period.start.addingTimeInterval((period.duration - width) / 2), duration: width)
    }
}

private struct PeriodPlot: View {
    let rows: [UsageBucket]
    let axis: PeriodAxis
    let money: Bool
    let color: Color
    let average: Double?
    let budget: Double?
    @Environment(\.locale) private var locale
    @State private var hover: Date?
    private func amount(_ row: UsageBucket) -> Double? {
        money ? row.usage.cost : Double(row.usage.totalTokens)
    }
    private var selected: UsageBucket? {
        guard let hover else { return nil }
        return rows.first { $0.date == hover }
    }
    var body: some View {
        let focus = selected
        VStack(spacing: 9) {
            Chart {
                ForEach(rows, id: \.date) { row in
                    if let value = amount(row), let bar = axis.bar(at: row.date) {
                        RectangleMark(
                            xStart: .value(locale.text("Period"), bar.start),
                            xEnd: .value(locale.text("Period"), bar.end),
                            yStart: .value(locale.text(money ? "Cost" : "Tokens"), 0.0),
                            yEnd: .value(locale.text(money ? "Cost" : "Tokens"), value)
                        )
                        .accessibilityLabel(axis.unit.date(row.date, locale: locale))
                        .accessibilityValue(
                            money
                                ? locale.money(value)
                                : locale.format("%@ tokens", TDFormat.tokens(row.usage.totalTokens))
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
            .chartXScale(domain: axis.domain)
            .chartXAxis {
                AxisMarks(values: axis.ticks) { _ in
                    AxisTick(length: 3).foregroundStyle(TDColor.line)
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
                    // Center labels on the same plotted midpoints as the bars, including sparse periods.
                    if let anchor = proxy.plotFrame {
                        let plot = geo[anchor]
                        ForEach(axis.ticks, id: \.self) { date in
                            if let x = proxy.position(forX: date) {
                                Text(axis.label(date, locale: locale))
                                    .font(.caption).foregroundStyle(TDColor.sub)
                                    .fixedSize().position(x: plot.minX + x, y: plot.maxY + 12)
                                    .allowsHitTesting(false)
                            }
                        }
                    }
                    Color.clear.contentShape(.rect).onContinuousHover { phase in
                        if case .active(let point) = phase, let frame = proxy.plotFrame, geo[frame].contains(point)
                        {
                            hover = proxy.value(atX: point.x - geo[frame].minX, as: Date.self).map(axis.periodStart)
                        } else {
                            hover = nil
                        }
                    }
                }
            }
            .frame(height: 156).padding(.bottom, 16)
            HStack {
                if let focus {
                    Text(axis.unit.date(focus.date, locale: locale))
                    Spacer()
                    Text(
                        money
                            ? locale.money(focus.usage.cost)
                            : locale.format("%@ tokens", TDFormat.tokens(focus.usage.totalTokens))
                    )
                    .bold().foregroundStyle(color)
                } else {
                    Text(axis.unit.date(axis.domain.lowerBound, locale: locale))
                    Spacer()
                    if axis.lastStart != axis.domain.lowerBound {
                        Text(axis.unit.date(axis.lastStart, locale: locale))
                    }
                }
            }.foregroundStyle(TDColor.sub).font(.caption)
        }
    }
}
