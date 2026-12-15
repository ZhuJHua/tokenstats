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
    var agents: [String] = []
    @State private var tokens = false
    @State private var budgetOverride: Bool?
    @Environment(\.locale) private var locale
    private var money: Bool { costs && !tokens }
    private var color: Color { money ? TDColor.iris : TDColor.jade }

    private func format(_ value: Double) -> String {
        money
            ? TDFormat.axisCurrency(value, locale: locale)
            : TDFormat.tokens(Int(exactly: value.rounded()) ?? Int.max)
    }
    var body: some View {
        let periods = rows.compactMap { PeriodBar(row: $0, agents: agents, money: money) }
        let values = periods.map(\.total)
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
                    periods: periods, agents: agents, axis: PeriodAxis(range: snapshot.range, unit: unit),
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
    private let spansYears: Bool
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
        spansYears = !calendar.isDate(first, equalTo: end.addingTimeInterval(-1), toGranularity: .year)
        weekdays = unit == .daily && count <= 7 && !spansYears
        // Sample evenly across the whole range, even when a period has no rows.
        let limit = unit == .monthly ? 3 : (spansYears ? 2 : 4)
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

    func bar(at date: Date) -> DateInterval? {
        guard let period = calendar.dateInterval(of: unit.component, for: date) else { return nil }
        let width = min(period.duration * 0.66, domain.upperBound.timeIntervalSince(domain.lowerBound) * 0.14)
        return DateInterval(start: period.start.addingTimeInterval((period.duration - width) / 2), duration: width)
    }
}

// Keep the same calendar width and total for a bar in either presentation.
private struct PeriodBar {
    struct Segment {
        let index: Int
        let base: Double
        let value: Double
    }
    let date: Date
    let total: Double
    let segments: [Segment]

    init?(row: UsageBucket, agents: [String], money: Bool) {
        func amount(_ usage: UsageAmount) -> Double? {
            money ? usage.cost : Double(usage.totalTokens)
        }
        guard let total = amount(row.usage) else { return nil }
        self.date = row.date
        self.total = total
        var parts: [Segment] = []
        var base = 0.0
        for (index, id) in agents.enumerated() {
            guard let usage = row.byAgent[id], let value = amount(usage) else { continue }
            parts.append(Segment(index: index, base: base, value: value))
            base += value
        }
        // Some CLI reports only have agent attribution for a subset of dates.
        if agents.isEmpty || total - base > total.ulp * Double(agents.count) {
            parts.append(Segment(index: agents.count, base: base, value: total - base))
        }
        segments = parts
    }
}

private struct PeriodPlot: View {
    let periods: [PeriodBar]
    let agents: [String]
    let axis: PeriodAxis
    let money: Bool
    let color: Color
    let average: Double?
    let budget: Double?
    @Environment(\.locale) private var locale
    @State private var hover: Date?
    private var selected: PeriodBar? {
        guard let hover else { return nil }
        return periods.first { $0.date == hover }
    }
    private func display(_ value: Double) -> String {
        money
            ? locale.money(value)
            : locale.format("%@ tokens", TDFormat.tokens(Int(exactly: value.rounded()) ?? Int.max))
    }
    private func agentName(_ index: Int) -> String {
        index < agents.count ? DashboardProjector.agentName(agents[index]) : locale.text("Other")
    }
    private func tint(_ index: Int) -> Color {
        if agents.isEmpty { return color }
        return index < agents.count ? TDColor.model(index) : TDColor.sub
    }
    private func legend(_ focus: PeriodBar?) -> some View {
        let hasOther = periods.contains { $0.segments.last?.index == agents.count }
        let count = agents.count + (hasOther ? 1 : 0)
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 192), spacing: 18, alignment: .leading)], spacing: 8)
        {
            ForEach(0..<count, id: \.self) { index in
                HStack(spacing: 6) {
                    Circle().fill(tint(index)).frame(width: 8, height: 8)
                    Text(agentName(index))
                    if let focus {
                        Spacer(minLength: 0)
                        let value = focus.segments.first { $0.index == index }?.value
                        Text(value.map(display) ?? "—").monospacedDigit().foregroundStyle(TDColor.sub)
                    }
                }
            }
        }.font(.callout.weight(.medium)).padding(.top, 4)
    }

    var body: some View {
        let focus = selected
        VStack(spacing: 9) {
            Chart {
                ForEach(periods, id: \.date) { period in
                    if let bar = axis.bar(at: period.date) {
                        ForEach(period.segments, id: \.index) { part in
                            let shade = tint(part.index)
                            let date = axis.unit.date(period.date, locale: locale)
                            RectangleMark(
                                xStart: .value(locale.text("Period"), bar.start),
                                xEnd: .value(locale.text("Period"), bar.end),
                                yStart: .value(locale.text(money ? "Cost" : "Tokens"), part.base),
                                yEnd: .value(locale.text(money ? "Cost" : "Tokens"), part.base + part.value)
                            )
                            .accessibilityLabel(agents.isEmpty ? date : date + " · " + agentName(part.index))
                            .accessibilityValue(display(part.value))
                            .foregroundStyle(
                                LinearGradient(
                                    colors: [shade, shade.opacity(agents.isEmpty ? 0.52 : 0.82)],
                                    startPoint: .top, endPoint: .bottom)
                            )
                            .cornerRadius(agents.isEmpty ? 4 : 1)
                            .opacity(focus == nil || focus?.date == period.date ? 1 : 0.42)
                        }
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
                    Text(display(focus.total))
                        .bold().foregroundStyle(color)
                } else {
                    Text(axis.unit.date(axis.domain.lowerBound, locale: locale))
                    Spacer()
                    if axis.lastStart != axis.domain.lowerBound {
                        Text(axis.unit.date(axis.lastStart, locale: locale))
                    }
                }
            }.foregroundStyle(TDColor.sub).font(.caption)
            if !agents.isEmpty { legend(focus) }
        }
    }
}
