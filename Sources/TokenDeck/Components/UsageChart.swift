import Charts
import SwiftUI
import TokenDeckCore

enum ChartMode: String { case cost, tokens, trend }

struct UsageChart: View {
    @Environment(\.locale) private var locale
    let buckets: [UsageBucket], mode: ChartMode, costs: Bool
    var mini = false
    var monthly = false
    var agent: String?
    var dailyBudget: Double?
    /// Calendar-day average from the projector (daily buckets only); falls back to the mean of plotted buckets.
    var average: Double?
    @State private var selected: String?
    @State private var showBudget = false
    private var dollars: Bool { costs && mode != .tokens }
    private func usage(_ bucket: UsageBucket) -> UsageAmount? {
        if let agent { return bucket.byAgent[agent] }
        return bucket.usage
    }
    private func value(_ bucket: UsageBucket) -> Double? {
        guard let usage = usage(bucket) else { return nil }
        return dollars ? usage.cost : Double(usage.totalTokens)
    }
    private func formatted(_ n: Double) -> String { dollars ? locale.money(n) : TDFormat.tokens(Int(n)) }
    private func date(_ b: UsageBucket) -> String {
        monthly ? TDFormat.monthYear(b.date, locale: locale) : TDFormat.shortDate(b.date, locale: locale)
    }
    private var ticks: [String] {
        let count = min(buckets.count, mini ? 2 : 8)
        guard count > 1 else { return buckets.map(\.period) }
        return (0..<count).map { buckets[$0 * (buckets.count - 1) / (count - 1)].period }
    }
    var body: some View {
        let values = buckets.compactMap(value)
        let peak = values.max() ?? 0
        let mean = average ?? values.reduce(0, +) / Double(max(1, values.count))
        let singlePoint = values.count == 1
        let hoveredBucket = selected.flatMap { period in buckets.first { $0.period == period } }
        VStack(alignment: .leading, spacing: 12) {
            if !mini {
                HStack {
                    swatch(mode == .tokens ? "Direct tokens" : dollars ? "Cost" : "Tokens", TDColor.data)
                    if mode == .tokens { swatch("Cache reads", TDColor.cache) }
                    Spacer(minLength: 12)
                    if let hoveredBucket {
                        hoverReadout(for: hoveredBucket, compact: false)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(TDColor.track, in: .capsule)
                            .fixedSize()
                    } else if mode == .trend {
                        let label = locale.format("Mean %@", values.isEmpty ? "—" : formatted(mean))
                        if dailyBudget != nil && dollars {
                            Button(label) { showBudget.toggle() }.buttonStyle(.plain).help(
                                locale.text("Show or hide the daily budget"))
                        } else {
                            Text(label)
                        }
                    } else {
                        Text(locale.text(dollars ? "USD" : "Tokens"))
                    }
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(TDColor.sub)
                .frame(minHeight: 20)
            }
            if buckets.isEmpty {
                EmptyState()
            } else {
                Chart {
                    ForEach(buckets, id: \.period) { b in
                        marks(b, peak: peak, singlePoint: singlePoint)
                    }
                    if mode == .trend && !values.isEmpty {
                        RuleMark(y: .value(locale.text("Mean"), mean)).foregroundStyle(TDColor.mid).lineStyle(
                            .init(dash: [4, 4]))
                        if dollars, showBudget, let dailyBudget {
                            RuleMark(y: .value(locale.text("Daily budget"), dailyBudget)).foregroundStyle(
                                TDColor.axis
                            )
                            .annotation(position: .topTrailing) {
                                Text(locale.text("Daily budget")).font(.caption2)
                            }
                        }
                    }
                    if let hoveredBucket {
                        RuleMark(x: .value(locale.text("Period"), hoveredBucket.period))
                            .foregroundStyle(TDColor.mid.opacity(0.6))
                            .lineStyle(.init(lineWidth: 1, dash: [3, 3]))
                            .zIndex(-1)
                    }
                }.chartXScale(domain: buckets.map(\.period)).chartXSelection(value: $selected).chartHoverX(
                    $selected
                )
                .onExitCommand { selected = nil }
                .chartXAxis {
                    AxisMarks(values: ticks) { v in
                        AxisValueLabel {
                            if let b = buckets.first(where: { $0.period == v.as(String.self) }) { Text(date(b)) }
                        }
                        .foregroundStyle(TDColor.axis)
                    }
                }.chartYAxis {
                    if !mini {
                        AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { v in
                            AxisGridLine(stroke: .init(dash: v.as(Double.self) == 0 ? [] : [3, 4])).foregroundStyle(
                                TDColor.line)
                            AxisValueLabel {
                                if let n = v.as(Double.self) {
                                    Text(
                                        dollars ? TDFormat.axisCurrency(n, locale: locale) : TDFormat.tokens(Int(n))
                                    )
                                }
                            }
                            .foregroundStyle(TDColor.axis)
                        }
                    }
                }
                .overlay(alignment: .top) {
                    if mini, let hoveredBucket {
                        hoverReadout(for: hoveredBucket, compact: true)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .tdGlass(in: Capsule())
                            .fixedSize()
                            .allowsHitTesting(false)
                            .padding(.top, 2)
                    }
                }
                .frame(height: mini ? 68 : 174)
            }
        }
    }
    @ViewBuilder private func hoverReadout(for b: UsageBucket, compact: Bool) -> some View {
        HStack(spacing: 5) {
            Text(date(b)).foregroundStyle(TDColor.sub)
            if let amount = usage(b) {
                if compact {
                    Text(
                        dollars ? locale.money(amount.cost) : TDFormat.tokens(amount.totalTokens)
                    ).foregroundStyle(TDColor.ink).fontWeight(.medium)
                } else {
                    Text(
                        (costs ? locale.money(amount.cost) + " · " : "")
                            + locale.format("%@ tokens", TDFormat.tokens(amount.totalTokens))
                    ).foregroundStyle(TDColor.ink).fontWeight(.medium)
                }
            }
        }
        .font(.caption.monospacedDigit())
        .lineLimit(1)
    }
    private func swatch(_ key: String, _ color: Color) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 7, height: 7)
            Text(locale.text(key))
        }
    }
    @ChartContentBuilder private func marks(_ b: UsageBucket, peak: Double, singlePoint: Bool) -> some ChartContent {
        let x = PlottableValue.value(locale.text("Period"), b.period)
        if mode == .tokens {
            let direct = b.usage.input + b.usage.output + b.usage.cacheWrite
            BarMark(x: x, y: .value(locale.text("Direct tokens"), direct)).foregroundStyle(TDColor.data)
                .accessibilityLabel(date(b) + ", " + locale.text("Direct tokens")).accessibilityValue(
                    TDFormat.tokens(direct))
            BarMark(x: x, y: .value(locale.text("Cache reads"), b.usage.cacheRead)).foregroundStyle(TDColor.cache)
                .accessibilityLabel(date(b) + ", " + locale.text("Cache reads")).accessibilityValue(
                    TDFormat.tokens(b.usage.cacheRead))
        } else if let n = value(b) {
            if mode == .trend {
                AreaMark(x: x, y: .value(locale.text("Amount"), n)).foregroundStyle(
                    LinearGradient(
                        colors: [TDColor.data.opacity(0.14), .clear], startPoint: .top, endPoint: .bottom)
                ).accessibilityHidden(true)
                LineMark(x: x, y: .value(locale.text("Amount"), n)).foregroundStyle(TDColor.data).lineStyle(
                    .init(lineWidth: 2)
                )
                .symbol { if singlePoint { Circle().fill(TDColor.data).frame(width: 5, height: 5) } }
                .accessibilityLabel(date(b)).accessibilityValue(formatted(n))
            } else {
                BarMark(x: x, y: .value(locale.text("Amount"), n), width: .ratio(mini ? 0.78 : 0.52))
                    .cornerRadius(3).foregroundStyle(
                        n == peak ? TDColor.data : n > peak * 0.7 ? TDColor.mid : TDColor.cache
                    )
                    .accessibilityLabel(date(b)).accessibilityValue(formatted(n))
                    .annotation(position: .top) {
                        if !mini && buckets.count <= 8 && n == peak {
                            Text(formatted(n)).font(.caption2.monospacedDigit())
                        }
                    }
            }
        }
    }
}
extension View {
    /// Resolve pointer locations relative to the plot, excluding axes and legends.
    func chartHoverX<Value: Plottable>(_ selection: Binding<Value?>) -> some View {
        chartOverlay { proxy in
            GeometryReader { geometry in
                Color.clear.contentShape(Rectangle()).onContinuousHover { phase in
                    guard case .active(let pointer) = phase, let anchor = proxy.plotFrame else {
                        selection.wrappedValue = nil
                        return
                    }
                    let plot = geometry[anchor]
                    selection.wrappedValue =
                        plot.contains(pointer) ? proxy.value(atX: pointer.x - plot.minX) : nil
                }
            }
        }
    }
}
