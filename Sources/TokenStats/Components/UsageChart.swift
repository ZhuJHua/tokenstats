import Charts
import SwiftUI
import TokenStatsCore

struct CompositeLegend: View {
    let average: Double?
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 2).fill(TDColor.bar).frame(width: 8, height: 8)
            Text(locale.text("Tokens"))
            Capsule().fill(TDColor.accent).frame(width: 18, height: 2)
                .overlay { Circle().fill(TDColor.accent).frame(width: 6, height: 6) }
                .padding(.leading, 8)
            Text(locale.text("Cost"))
                .help(average.map { locale.text("Daily average") + " · " + locale.money($0) } ?? locale.text("Cost"))
        }.font(.system(size: 11)).foregroundStyle(TDColor.secondary).fixedSize()
    }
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
    var agents: [String] = []
    var byCost = false
    var rangeOverride: Range<Date>? = nil
    var averageOverride: Double? = nil
    var focalDate: Date? = nil
    var selectedDate: Date? = nil
    var onSelect: ((UsageBucket) -> Void)? = nil

    var body: some View {
        let axis = PeriodAxis(range: rangeOverride ?? snapshot.range, unit: unit)
        let money = !agents.isEmpty && costs && byCost
        let buckets = UsageBucket.chartSeries(rows, domain: axis.domain, unit: unit, calendar: axis.calendar)
        let periods = buckets.map { PeriodBar(row: $0, agents: agents, money: money) }
        if let tokenPeak = periods.max(by: { $0.tokens < $1.tokens }) {
            let segments = costs ? UsageBucket.chartCostSegments(buckets) : []
            let peak = segments.joined().max { $0.cost < $1.cost }
            let average = costs && agents.isEmpty && unit == .daily
                ? (rangeOverride != nil ? averageOverride : (averageOverride ?? snapshot.trendAverage))
                : nil
            let scale = UsageChartScale(tokens: tokenPeak.tokens, cost: peak?.cost ?? 0, average: average)
            PeriodPlot(
                buckets: buckets, periods: periods, tokenPeak: tokenPeak.date,
                costPeak: peak.map { periods[$0.index].date },
                costSegments: segments, agents: agents,
                axis: axis, costs: costs, money: money, scale: scale, average: average,
                focalDate: focalDate, selectedDate: selectedDate, onSelect: onSelect)
        } else {
            EmptyState()
        }
    }
}

extension UsageBucket {
    // Reconcile chart and ledger against the same bucket totals, including partially attributed weeks.
    var unattributedUsage: UsageAmount? {
        var remainder = usage
        var attributedCost = 0.0
        for amount in byAgent.values {
            remainder.input = max(0, remainder.input - amount.input)
            remainder.output = max(0, remainder.output - amount.output)
            remainder.cacheRead = max(0, remainder.cacheRead - amount.cacheRead)
            remainder.cacheWrite = max(0, remainder.cacheWrite - amount.cacheWrite)
            remainder.totalTokens = max(0, remainder.totalTokens - amount.totalTokens)
            attributedCost += amount.cost ?? 0
        }
        if let cost = usage.cost {
            let difference = cost - attributedCost
            remainder.cost = difference > cost.ulp * Double(byAgent.count) ? difference : nil
        }
        return remainder.totalTokens > 0 || (remainder.cost ?? 0) > 0 ? remainder : nil
    }
}

private struct PeriodBar {
    struct Segment {
        let index: Int
        let base: Double
        let value: Double
    }
    let date: Date
    let resolvedCost: Double?
    let tokens: Int
    let direct: Int
    let cached: Int
    let segments: [Segment]

    init(row: UsageBucket, agents: [String], money: Bool) {
        func amount(_ usage: UsageAmount) -> Double {
            money ? usage.cost ?? 0 : Double(usage.totalTokens)
        }
        date = row.date
        resolvedCost = row.resolvedChartCost
        tokens = row.usage.totalTokens
        direct = row.usage.direct
        cached = row.usage.cached
        var parts: [Segment] = []
        var base = 0.0
        if agents.isEmpty {
            parts.append(Segment(index: 0, base: 0, value: Double(tokens)))
        } else {
            for (index, id) in agents.enumerated() {
                guard let usage = row.byAgent[id] else { continue }
                let value = amount(usage)
                parts.append(Segment(index: index, base: base, value: value))
                base += value
            }
            if let remainder = row.unattributedUsage {
                parts.append(Segment(index: agents.count, base: base, value: amount(remainder)))
            }
        }
        segments = parts
    }
}

private struct PeriodPlot: View {
    let buckets: [UsageBucket]
    let periods: [PeriodBar]
    let tokenPeak: Date
    let costPeak: Date?
    let costSegments: [[(index: Int, cost: Double)]]
    let agents: [String]
    let axis: PeriodAxis
    let costs: Bool
    let money: Bool
    let scale: UsageChartScale
    private var composite: Bool { costs && agents.isEmpty }
    let average: Double?
    let focalDate: Date?
    let selectedDate: Date?
    let onSelect: ((UsageBucket) -> Void)?
    @Environment(\.locale) private var locale
    @State private var hover: Date?
    @State private var plotWidth: CGFloat = 800

    private var focalStart: Date? { focalDate.map(axis.periodStart) }
    private var selectedStart: Date? { selectedDate.map(axis.periodStart) }

    private var selected: PeriodBar? {
        guard let hover else { return nil }
        return periods.first { axis.periodStart($0.date) == hover }
    }

    private func display(_ value: Double) -> String {
        money ? locale.money(value) : TDFormat.tokens(Int(exactly: value.rounded()) ?? Int.max)
    }

    private func category(_ index: Int) -> String {
        return index < agents.count ? DashboardProjector.agentName(agents[index]) : locale.text("Other")
    }

    private func shade(_ index: Int, highlighted: Bool) -> Color {
        if !agents.isEmpty { return index < agents.count ? TDColor.agent(index) : TDColor.tertiary }
        return highlighted ? (costs ? TDColor.slate : TDColor.accent) : TDColor.bar
    }

    private func readout(_ period: PeriodBar) -> String {
        var parts = [axis.unit.date(period.date, locale: locale)]
        parts.append(locale.format("%@ tokens", TDFormat.tokens(period.tokens)))
        if costs { parts.append(locale.money(period.resolvedCost)) }
        if !agents.isEmpty {
            parts += period.segments.map { category($0.index) + " " + display($0.value) }
        } else if !costs {
            parts.append(locale.text("Direct") + " " + TDFormat.tokens(period.direct))
            parts.append(locale.text("Cached") + " " + TDFormat.tokens(period.cached))
        }
        return parts.joined(separator: "  ·  ")
    }

    var body: some View {
        let focus = selected
        let upper = money ? scale.costUpper : scale.tokenUpper
        let ticks = (0...4).map { Double($0) * upper / 4 }
        let focal = focalStart
        let pinned = selectedStart
        let defaultHighlight: Date? = (focus == nil && focal == nil && pinned == nil && !costs) ? tokenPeak : nil
        Chart {
            ForEach(periods, id: \.date) { period in
                if let interval = axis.bar(at: period.date, plotWidth: plotWidth) {
                    let periodStart = axis.periodStart(period.date)
                    let isHovered = focus.map { axis.periodStart($0.date) == periodStart } ?? false
                    let isFocal = focal == periodStart
                    let isSelected = pinned == periodStart
                    let highlighted = isHovered || isFocal || isSelected || defaultHighlight == period.date
                    let dimmed = !agents.isEmpty && focal != nil && !isFocal && !isHovered && !isSelected
                    bars(period, interval: interval, highlighted: highlighted, dimmed: dimmed)
                }
            }
            if composite {
                if let average {
                    RuleMark(y: .value(locale.text("Daily average"), scale.scaledCost(average)))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 5]))
                        .foregroundStyle(TDColor.accent.opacity(0.35))
                        .accessibilityValue(locale.money(average))
                }
                if let focus, let bar = axis.bar(at: focus.date, plotWidth: plotWidth) {
                    RuleMark(x: .value(locale.text("Date"), bar.start.addingTimeInterval(bar.duration / 2)))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 3]))
                        .foregroundStyle(TDColor.accent.opacity(0.5))
                }
                ForEach(costSegments.indices, id: \.self) { segmentIndex in
                    ForEach(costSegments[segmentIndex], id: \.index) { point in
                        let period = periods[point.index]
                        if let bar = axis.bar(at: period.date, plotWidth: plotWidth) {
                            let periodStart = axis.periodStart(period.date)
                            let emphasized =
                                (focus.map { axis.periodStart($0.date) == periodStart } ?? false)
                                || focal == periodStart || pinned == periodStart
                            curve(period, cost: point.cost, segmentIndex: segmentIndex,
                                  isSingleton: costSegments[segmentIndex].count == 1,
                                  at: bar.start.addingTimeInterval(bar.duration / 2), focused: emphasized)
                        }
                    }
                }
            }
        }
        .chartXScale(domain: axis.domain, range: .plotDimension(padding: 0))
        .chartYScale(domain: 0...upper, range: .plotDimension(startPadding: 0, endPadding: 13))
        .chartXAxis(.hidden)
        .chartYAxis {
            AxisMarks(position: .leading, values: ticks) { tick in
                AxisGridLine().foregroundStyle(TDColor.grid)
                AxisValueLabel {
                    if let value = tick.as(Double.self) {
                        Text(money ? TDFormat.axisCurrency(value, locale: locale) : display(value))
                            .font(.system(size: 11)).foregroundStyle(TDColor.secondary)
                    }
                }
            }
            if composite {
                AxisMarks(position: .trailing, values: ticks) { tick in
                    AxisValueLabel {
                        if let value = tick.as(Double.self) {
                            Text(TDFormat.axisCurrency(scale.cost(at: value), locale: locale))
                                .font(.system(size: 11)).foregroundStyle(TDColor.accent.opacity(0.85))
                        }
                    }
                }
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geo in
                if let anchor = proxy.plotFrame {
                    let plot = geo[anchor]
                    if let focal,
                       let focalPeriod = periods.first(where: { axis.periodStart($0.date) == focal }),
                       focalPeriod.tokens == 0,
                       let interval = axis.bar(at: focalPeriod.date, plotWidth: plot.width),
                       let xStart = proxy.position(forX: interval.start),
                       let xEnd = proxy.position(forX: interval.end)
                    {
                        Capsule()
                            .fill(TDColor.accent.opacity(0.45))
                            .frame(width: max(12, xEnd - xStart), height: 2)
                            .position(x: plot.minX + (xStart + xEnd) / 2, y: plot.maxY - 1)
                            .allowsHitTesting(false)
                    }
                    ForEach(axis.ticks(plotWidth: plot.width), id: \.self) { date in
                        if let x = proxy.position(forX: date) {
                            let isFocalTick = focal.map { axis.periodStart(date) == $0 } ?? false
                            Text(axis.label(date, locale: locale))
                                .font(.system(size: 11, weight: isFocalTick ? .semibold : .regular))
                                .foregroundStyle(isFocalTick ? TDColor.ink : TDColor.secondary).fixedSize()
                                .position(x: plot.minX + x, y: plot.maxY + 16)
                        }
                    }
                    Color.clear.contentShape(.rect)
                        .interactivePointer(onSelect != nil && hover != nil)
                        .onChange(of: plot.width, initial: true) { plotWidth = plot.width }
                        .onContinuousHover { phase in
                            if case .active(let point) = phase, plot.contains(point) {
                                hover = proxy.value(atX: point.x - plot.minX, as: Date.self).map(axis.periodStart)
                            } else {
                                hover = nil
                            }
                        }
                        .gesture(
                            SpatialTapGesture().onEnded { value in
                                guard let onSelect, plot.contains(value.location),
                                      let rawDate = proxy.value(atX: value.location.x - plot.minX, as: Date.self)
                                else { return }
                                let tapped = axis.periodStart(rawDate)
                                if let bucket = buckets.first(where: { axis.periodStart($0.date) == tapped }) {
                                    onSelect(bucket)
                                }
                            }
                        )
                    if let focus, let bar = axis.bar(at: focus.date, plotWidth: plot.width),
                        let x = proxy.position(forX: bar.start.addingTimeInterval(bar.duration / 2))
                    {
                        HoverPill(text: readout(focus), x: plot.minX + x)
                            .allowsHitTesting(false)
                    }
                }
            }
        }
        .padding(.bottom, 23)
        .onHover { if !$0 { hover = nil } }
        .onDisappear { hover = nil }
        .onExitCommand(perform: hover != nil ? { hover = nil } : nil)
    }

    @ChartContentBuilder
    private func bars(_ period: PeriodBar, interval: DateInterval, highlighted: Bool, dimmed: Bool) -> some ChartContent {
        ForEach(period.segments.filter { $0.value > 0 }, id: \.index) { part in
            let radius: CGFloat = part.index == period.segments.last(where: { $0.value > 0 })?.index ? 6 : 0
            let label = axis.unit.date(period.date, locale: locale)
            RectangleMark(
                xStart: .value("x", interval.start), xEnd: .value("x", interval.end),
                yStart: .value("y", part.base), yEnd: .value("y", part.base + part.value)
            )
            .clipShape(UnevenRoundedRectangle(topLeadingRadius: radius, topTrailingRadius: radius))
            .foregroundStyle(shade(part.index, highlighted: highlighted).opacity(dimmed ? 0.45 : 1))
            .accessibilityLabel(agents.isEmpty ? label : label + " · " + category(part.index))
            .accessibilityValue(display(part.value))
        }
    }

    @ChartContentBuilder
    private func curve(
        _ period: PeriodBar, cost: Double, segmentIndex: Int, isSingleton: Bool, at day: Date, focused: Bool
    ) -> some ChartContent {
        let x = PlottableValue.value(locale.text("Date"), day)
        let y = PlottableValue.value(locale.text("Cost"), scale.scaledCost(cost))
        let series = PlottableValue.value("Segment", segmentIndex)
        AreaMark(x: x, y: y, series: series, stacking: .unstacked).interpolationMethod(.monotone)
            .foregroundStyle(
                LinearGradient(
                    colors: [TDColor.accent.opacity(0.08), .clear], startPoint: .top, endPoint: .bottom)
            )
            .accessibilityHidden(true)
        LineMark(x: x, y: y, series: series).interpolationMethod(.monotone).lineStyle(StrokeStyle(lineWidth: 2.2))
            .foregroundStyle(TDColor.accent).accessibilityLabel(axis.unit.date(period.date, locale: locale))
            .accessibilityValue(locale.money(cost))
        if isSingleton || focused || period.date == costPeak || (periods.count < 32 && cost > 0) {
            let size: CGFloat = focused ? 10 : period.date == costPeak ? 9 : 6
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

    var body: some View {
        ClampedHoverPillLayout(x: x, y: 16) {
            Text(text).lineLimit(1).minimumScaleFactor(0.5)
                .font(.system(size: 12, weight: .medium)).monospacedDigit()
                .padding(.horizontal, 14).padding(.vertical, 8).tdGlass(Capsule())
                .shadow(color: TDColor.shadow, radius: 6, y: 2)
        }
    }
}

private struct ClampedHoverPillLayout: Layout {
    let x: CGFloat
    let y: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let size = proposal.replacingUnspecifiedDimensions(by: CGSize(width: 0, height: 2 * y))
        return CGSize(width: size.width.isFinite ? size.width : 0, height: size.height.isFinite ? size.height : 2 * y)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let pill = subviews[0]
        let available = ProposedViewSize(width: bounds.width, height: nil)
        let halfWidth = min(bounds.width, pill.sizeThatFits(available).width) / 2
        let center = min(bounds.maxX - halfWidth, max(bounds.minX + halfWidth, bounds.minX + x))
        pill.place(at: CGPoint(x: center, y: bounds.minY + y), anchor: .center, proposal: available)
    }
}
