import Charts
import SwiftUI
import TokenDeckCore

enum ChartMode: String, CaseIterable {
    case cost = "Cost"
    case tokens = "Tokens"
    case trend = "Trend"
}

struct ChartLegend: View {
    let labels: [String]
    let colors: [Color]
    var body: some View {
        HStack(spacing: 13) {
            ForEach(labels.indices, id: \.self) { i in
                HStack(spacing: 5) {
                    RoundedRectangle(cornerRadius: 2).fill(colors[i]).frame(width: 8, height: 8)
                    Text(labels[i])
                }
            }
        }.font(.system(size: 11)).foregroundStyle(TDColor.secondary).lineLimit(1)
    }
}

struct UsageChart: View {
    let rows: [UsageBucket]
    let unit: Granularity
    let costs: Bool
    let snapshot: DashboardSnapshot
    var mode: ChartMode = .cost
    var agents: [String] = []
    private var money: Bool { costs && mode != .tokens }

    var body: some View {
        // Keep the trend and its daily baseline in the same units when overview bars switch to weeks.
        let dailyTrend = mode == .trend && unit != .daily
        let periods =
            dailyTrend
            ? snapshot.trend.map { PeriodBar(point: $0, money: money) }
            : rows.compactMap { PeriodBar(row: $0, agents: agents, money: money, split: mode == .tokens) }
        let average = money ? snapshot.trendAverage : snapshot.dailyAvgTokens
        if let peak = periods.max(by: { $0.total < $1.total }) {
            PeriodPlot(
                periods: periods, peak: peak.date, agents: agents,
                axis: PeriodAxis(range: snapshot.range, unit: dailyTrend ? .daily : unit), costs: costs,
                money: money,
                mode: mode, average: average)
        } else {
            EmptyState()
        }
    }
}

private struct PeriodBar {
    struct Segment {
        let index: Int
        let base: Double
        let value: Double
    }
    let date: Date
    let cost: Double?
    let tokens: Int
    let direct: Int
    let total: Double
    let segments: [Segment]

    init(point: TrendPoint, money: Bool) {
        date = point.date
        cost = money ? point.value : nil
        tokens = point.totalTokens ?? 0
        direct = 0
        total = money ? point.value : Double(tokens)
        segments = []
    }

    init?(row: UsageBucket, agents: [String], money: Bool, split: Bool) {
        func amount(_ usage: UsageAmount) -> Double? {
            money ? usage.cost : Double(usage.totalTokens)
        }
        guard let total = amount(row.usage) else { return nil }
        date = row.date
        cost = row.usage.cost
        tokens = row.usage.totalTokens
        direct = row.usage.direct
        self.total = total
        var parts: [Segment] = []
        var base = 0.0
        if split {
            base = Double(row.usage.direct)
            parts.append(Segment(index: 0, base: 0, value: base))
            parts.append(Segment(index: 1, base: base, value: max(0, total - base)))
        } else {
            for (index, id) in agents.enumerated() {
                guard let usage = row.byAgent[id], let value = amount(usage) else { continue }
                parts.append(Segment(index: index, base: base, value: value))
                base += value
            }
            if agents.isEmpty || total - base > total.ulp * Double(agents.count) {
                parts.append(Segment(index: agents.count, base: base, value: total - base))
            }
        }
        segments = parts
    }
}

private struct PeriodPlot: View {
    let periods: [PeriodBar]
    let peak: Date
    let agents: [String]
    let axis: PeriodAxis
    let costs: Bool
    let money: Bool
    let mode: ChartMode
    let average: Double?
    @Environment(\.locale) private var locale
    @State private var hover: Date?
    @State private var plotWidth: CGFloat = 800

    private var selected: PeriodBar? {
        guard let hover else { return nil }
        return periods.first { axis.periodStart($0.date) == hover }
    }

    private func display(_ value: Double) -> String {
        money ? locale.money(value) : TDFormat.tokens(Int(exactly: value.rounded()) ?? Int.max)
    }

    private func category(_ index: Int) -> String {
        if mode == .tokens { return locale.text(index == 0 ? "Direct" : "Cached") }
        return index < agents.count ? DashboardProjector.agentName(agents[index]) : locale.text("Other")
    }

    private func shade(_ index: Int, highlighted: Bool) -> Color {
        if !agents.isEmpty { return TDColor.agent(index) }
        if mode == .tokens { return index == 0 ? TDColor.accent : TDColor.cache }
        return highlighted ? TDColor.accent : TDColor.bar
    }

    private func readout(_ period: PeriodBar) -> String {
        var parts = [axis.unit.date(period.date, locale: locale)]
        if costs { parts.append(locale.money(period.cost)) }
        parts.append(locale.format("%@ tokens", TDFormat.tokens(period.tokens)))
        if mode == .tokens {
            parts.append(category(0) + " " + TDFormat.tokens(period.direct))
            parts.append(
                category(1) + " " + TDFormat.tokens(max(0, period.tokens - period.direct)))
        } else if !agents.isEmpty {
            parts += period.segments.map { category($0.index) + " " + display($0.value) }
        }
        return parts.joined(separator: "  ·  ")
    }

    var body: some View {
        let focus = selected
        let ceiling = max(periods.map(\.total).max() ?? 0, mode == .trend ? average ?? 0 : 0)
        let magnitude = pow(10.0, floor(log10(max(ceiling, 0.0001))))
        let upper = ceiling > 0 ? ceil(ceiling / magnitude * 2) * magnitude / 2 : 1
        Chart {
            ForEach(periods, id: \.date) { period in
                if let interval = axis.bar(at: period.date, plotWidth: plotWidth) {
                    if mode == .trend {
                        curve(
                            period, at: interval.start.addingTimeInterval(interval.duration / 2),
                            focused: focus?.date == period.date)
                    } else {
                        bars(period, interval: interval, highlighted: (focus?.date ?? peak) == period.date)
                    }
                }
            }
            if mode == .trend, let average {
                RuleMark(y: .value(locale.text("Mean"), average))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 5])).foregroundStyle(
                        TDColor.accent.opacity(0.45)
                    )
                    .annotation(position: .top, alignment: .trailing, spacing: 3) {
                        Text(locale.format("Daily avg %@", display(average))).font(.system(size: 11))
                            .foregroundStyle(TDColor.accent).padding(.horizontal, 3).background(TDColor.surface)
                    }
            }
        }
        .chartXScale(domain: axis.domain, range: .plotDimension(padding: 0))
        .chartYScale(domain: 0...upper, range: .plotDimension(startPadding: 0, endPadding: 13))
        .chartXAxis(.hidden)
        .chartYAxis {
            AxisMarks(position: .leading, values: (0...4).map { Double($0) * upper / 4 }) { tick in
                AxisGridLine().foregroundStyle(TDColor.grid)
                AxisValueLabel {
                    if let value = tick.as(Double.self) {
                        Text(money ? TDFormat.axisCurrency(value, locale: locale) : display(value))
                            .font(.system(size: 11)).foregroundStyle(TDColor.secondary)
                    }
                }
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geo in
                if let anchor = proxy.plotFrame {
                    let plot = geo[anchor]
                    ForEach(axis.ticks, id: \.self) { date in
                        if let x = proxy.position(forX: date) {
                            Text(axis.label(date, locale: locale)).font(.system(size: 11))
                                .foregroundStyle(TDColor.secondary).fixedSize()
                                .position(x: plot.minX + x, y: plot.maxY + 16)
                        }
                    }
                    Color.clear.contentShape(.rect)
                        .onChange(of: plot.width, initial: true) { plotWidth = plot.width }
                        .onContinuousHover { phase in
                            if case .active(let point) = phase, plot.contains(point) {
                                hover = proxy.value(atX: point.x - plot.minX, as: Date.self).map(axis.periodStart)
                            } else {
                                hover = nil
                            }
                        }
                    if let focus, let bar = axis.bar(at: focus.date, plotWidth: plot.width),
                        let x = proxy.position(forX: bar.start.addingTimeInterval(bar.duration / 2))
                    {
                        HoverPill(text: readout(focus), x: plot.minX + x, width: geo.size.width)
                            .allowsHitTesting(false)
                    }
                }
            }
        }
        .padding(.bottom, 23)
        .onHover { if !$0 { hover = nil } }
        .onDisappear { hover = nil }
        .onExitCommand { hover = nil }
    }

    @ChartContentBuilder
    private func bars(_ period: PeriodBar, interval: DateInterval, highlighted: Bool) -> some ChartContent {
        ForEach(period.segments.filter { $0.value > 0 }, id: \.index) { part in
            let radius: CGFloat = part.index == period.segments.last(where: { $0.value > 0 })?.index ? 6 : 0
            let label = axis.unit.date(period.date, locale: locale)
            RectangleMark(
                xStart: .value("x", interval.start), xEnd: .value("x", interval.end),
                yStart: .value("y", part.base), yEnd: .value("y", part.base + part.value)
            )
            .clipShape(UnevenRoundedRectangle(topLeadingRadius: radius, topTrailingRadius: radius))
            .foregroundStyle(shade(part.index, highlighted: highlighted))
            .accessibilityLabel(agents.isEmpty && mode != .tokens ? label : label + " · " + category(part.index))
            .accessibilityValue(display(part.value))
        }
    }

    @ChartContentBuilder
    private func curve(_ period: PeriodBar, at day: Date, focused: Bool) -> some ChartContent {
        let x = PlottableValue.value(locale.text("Date"), day)
        let y = PlottableValue.value(locale.text(money ? "Cost" : "Tokens"), period.total)
        AreaMark(x: x, y: y).interpolationMethod(.catmullRom)
            .foregroundStyle(
                LinearGradient(
                    colors: [TDColor.accent.opacity(0.12), .clear], startPoint: .top, endPoint: .bottom)
            )
            .accessibilityHidden(true)
        LineMark(x: x, y: y).interpolationMethod(.catmullRom).lineStyle(StrokeStyle(lineWidth: 2.4))
            .foregroundStyle(TDColor.accent).accessibilityLabel(axis.unit.date(period.date, locale: locale))
            .accessibilityValue(display(period.total))
        if focused {
            RuleMark(x: x).lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 3])).foregroundStyle(
                TDColor.accent.opacity(0.5))
        }
        if focused || period.date == peak || periods.count < 32 {
            let size: CGFloat = focused ? 10 : period.date == peak ? 9 : 6
            PointMark(x: x, y: y).symbol {
                Circle().fill(focused ? TDColor.surface : TDColor.accent)
                    .stroke(focused ? TDColor.accent : TDColor.surface, lineWidth: 1.5)
                    .frame(width: size, height: size)
            }.accessibilityHidden(true)
        }
    }
}

struct HoverPill: View {
    let text: String
    let x: CGFloat
    let width: CGFloat
    @State private var measured: CGFloat = 0

    var body: some View {
        ViewThatFits(in: .horizontal) {
            Text(text).fixedSize()
            Text(text).lineLimit(1).minimumScaleFactor(0.5).fixedSize(horizontal: false, vertical: true)
        }.font(.system(size: 12, weight: .medium)).monospacedDigit()
            .padding(.horizontal, 14).padding(.vertical, 8).tdGlass(Capsule())
            .shadow(color: TDColor.shadow, radius: 6, y: 2)
            .onGeometryChange(for: CGFloat.self) {
                $0.size.width
            } action: {
                measured = $0
            }
            .position(x: min(width - measured / 2, max(measured / 2, x)), y: 16)
    }
}
