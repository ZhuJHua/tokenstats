import Charts
import SwiftUI
import TokenDeckCore

private struct SeriesValue: Identifiable {
    let series: String, amount: Double, color: Color
    var id: String { series }
}
struct TokenStackedChart: View {
    @Environment(\.locale) private var locale
    let buckets: [UsageBucket], costVisible: Bool
    var byAgent = false, mini = false, monthly = false, height: CGFloat = 163, title = "Token usage"
    @State private var useCost = false
    @State private var hidden: Set<String> = []
    @State private var selected: String?
    private var dollars: Bool { useCost && costVisible && !mini }
    private func slices(_ b: UsageBucket) -> [SeriesValue] {
        if byAgent {
            return b.byAgent.keys.sorted().compactMap { id in
                guard let a = b.byAgent[id], let amount = dollars ? a.cost : Double(a.totalTokens) else {
                    return nil
                }
                return SeriesValue(
                    series: DashboardProjector.agentName(id), amount: amount, color: TDColor.agentColor(id))
            }
        }
        if dollars {
            return b.usage.cost.map { [SeriesValue(series: "Cost", amount: $0, color: TDColor.tokenInput)] }
                ?? []
        }
        return b.usage.split.map { SeriesValue(series: $0.0, amount: Double($0.1), color: $0.2) }
    }
    private var legend: [SeriesValue] {
        var seen = Set<String>()
        return buckets.flatMap(slices).filter { seen.insert($0.series).inserted }
    }
    private var ticks: [String] {
        let count = min(buckets.count, mini ? 7 : 6)
        guard count > 1 else { return buckets.map(\.period) }
        return (0..<count).map { buckets[$0 * (buckets.count - 1) / (count - 1)].period }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            if !mini {
                HStack {
                    Heading(
                        title,
                        byAgent
                            ? "Grouped by coding agent"
                            : dollars ? "Reported spend by period" : "Token volume by type")
                    Spacer()
                    if costVisible {
                        Segments(
                            options: [(false, "Tokens"), (true, "Cost")], selection: $useCost, title: "Usage")
                    } else {
                        Tag("Tokens")
                    }
                }
                ScrollView(.horizontal) {
                    HStack {
                        ForEach(legend) { item in
                            Button {
                                if !hidden.insert(item.id).inserted { hidden.remove(item.id) }
                            } label: {
                                HStack(spacing: 3) {
                                    Circle().fill(item.color).frame(width: 6, height: 6)
                                    Text(locale.text(item.series)).font(.caption)
                                }
                            }.buttonStyle(.plain).opacity(hidden.contains(item.id) ? 0.4 : 1)
                        }
                    }
                }.scrollIndicators(.hidden)
            }
            if buckets.isEmpty {
                EmptyState().frame(height: height)
            } else {
                Chart {
                    ForEach(buckets, id: \.date) { bucket in
                        ForEach(slices(bucket).filter { !hidden.contains($0.id) }) { item in
                            BarMark(
                                x: .value(locale.text("Period"), bucket.period),
                                y: .value(locale.text("Amount"), item.amount)
                            )
                            .accessibilityLabel(
                                TDFormat.fullDate(bucket.date, locale: locale) + ", " + locale.text(item.series)
                            )
                            .foregroundStyle(by: .value(locale.text("Series"), locale.text(item.series)))
                        }
                    }
                    if let selected, let b = buckets.first(where: { $0.period == selected }) {
                        RuleMark(x: .value(locale.text("Period"), selected)).foregroundStyle(TDColor.secondaryText)
                            .lineStyle(.init(dash: [2, 3])).annotation(
                                position: .overlay,
                                overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))
                            ) {
                                VStack(alignment: .leading) {
                                    Text(TDFormat.fullDate(b.date, locale: locale))
                                    ForEach(slices(b)) { s in
                                        Text(
                                            "\(locale.text(s.series))  \(dollars ? locale.money(s.amount) : Int(s.amount).formatted(.number.locale(locale)))"
                                        )
                                    }
                                    if mini && costVisible { Text(locale.money(b.usage.cost)) }
                                }.font(.caption.monospacedDigit()).padding(6).background(
                                    .regularMaterial, in: RoundedRectangle(cornerRadius: 7)
                                ).allowsHitTesting(false)
                            }
                    }
                }.chartForegroundStyleScale(
                    domain: legend.map { locale.text($0.series) }, range: legend.map(\.color)
                )
                .chartLegend(.hidden).chartXSelection(value: $selected).chartHoverX($selected).chartXAxis {
                    AxisMarks(values: ticks) { v in
                        AxisValueLabel {
                            if let period = v.as(String.self),
                                let b = buckets.first(where: { $0.period == period })
                            {
                                Text(
                                    mini
                                        ? TDFormat.shortWeekday(b.date, locale: locale)
                                        : monthly
                                            ? TDFormat.monthYear(b.date, locale: locale)
                                            : TDFormat.shortDate(b.date, locale: locale)
                                ).font(.caption)
                            }
                        }
                    }
                }.chartYAxis {
                    if !mini {
                        AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { v in
                            AxisGridLine(stroke: .init(dash: [2, 4])).foregroundStyle(TDColor.elevatedBorder)
                            AxisValueLabel {
                                if let n = v.as(Double.self) {
                                    Text(
                                        dollars
                                            ? TDFormat.axisCurrency(n, locale: locale) : TDFormat.tokens(Int(n))
                                    ).font(.caption.monospacedDigit())
                                }
                            }
                        }
                    }
                }.frame(minHeight: height, maxHeight: mini ? height : .infinity).accessibilityLabel(
                    locale.format("%@, %d periods", locale.text(title), buckets.count)
                ).onExitCommand { selected = nil }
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
