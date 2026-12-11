import Charts
import SwiftUI
import TokenDeckCore

struct CostTrendChart: View {
    @Environment(\.locale) private var locale
    let snapshot: DashboardSnapshot
    @State private var budget = false
    @State private var selected: Date?
    private func metric(_ n: Double) -> String { snapshot.costVisible ? locale.money(n) : TDFormat.tokens(Int(n)) }
    private var tickDates: [Date] {
        let points = snapshot.trend
        let count = min(points.count, 5)
        guard count > 1 else { return points.map(\.date) }
        return (0..<count).map { points[$0 * (points.count - 1) / (count - 1)].date }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Heading(
                    snapshot.costVisible ? "Cost trend" : "Token trend",
                    snapshot.costVisible ? "Daily spend over time" : "Daily token usage")
                Spacer()
                if let mean = snapshot.trendAverage {
                    let average = locale.format("Daily average %@", metric(mean))
                    if snapshot.dailyBudget != nil {
                        Button(average) { budget.toggle() }.buttonStyle(.plain).font(.caption.monospacedDigit())
                            .help(locale.text("Show or hide the daily budget"))
                    } else {
                        Text(average).font(.caption.monospacedDigit())
                    }
                }
            }
            if snapshot.trend.isEmpty {
                EmptyState()
            } else {
                Chart {
                    ForEach(snapshot.trend, id: \.date) { pt in
                        AreaMark(
                            x: .value(locale.text("Date"), pt.date), y: .value(locale.text("Usage"), pt.value)
                        )
                        .interpolationMethod(.monotone).foregroundStyle(
                            LinearGradient(
                                colors: [
                                    TDColor.tokenInput.opacity(0.30), TDColor.tokenInput.opacity(0.015),
                                ], startPoint: .top, endPoint: .bottom))
                        LineMark(
                            x: .value(locale.text("Date"), pt.date), y: .value(locale.text("Usage"), pt.value)
                        )
                        .interpolationMethod(.monotone).lineStyle(.init(lineWidth: 2.3))
                        .foregroundStyle(TDColor.tokenInput)
                        PointMark(
                            x: .value(locale.text("Date"), pt.date), y: .value(locale.text("Usage"), pt.value)
                        ).symbolSize(20)
                            .foregroundStyle(TDColor.tokenInput)
                    }
                    if let mean = snapshot.trendAverage {
                        RuleMark(y: .value(locale.text("Average"), mean)).lineStyle(.init(dash: [4, 4]))
                            .foregroundStyle(
                                TDColor.secondaryText.opacity(0.7))
                    }
                    if budget, let limit = snapshot.dailyBudget {
                        RuleMark(y: .value(locale.text("Budget"), limit)).lineStyle(.init(dash: [3, 3]))
                            .foregroundStyle(
                                TDColor.tokenCacheWrite)
                    }
                    if let selected,
                        let p = snapshot.trend.min(by: {
                            abs($0.date.timeIntervalSince(selected))
                                < abs($1.date.timeIntervalSince(selected))
                        })
                    {
                        RuleMark(x: .value(locale.text("Date"), p.date)).foregroundStyle(TDColor.secondaryText)
                            .annotation(
                                position: .overlay,
                                overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))
                            ) {
                                VStack {
                                    Text(TDFormat.fullDate(p.date, locale: locale))
                                    Text(metric(p.value))
                                    if snapshot.costVisible, let total = p.totalTokens {
                                        Text(locale.format("%@ tokens", TDFormat.tokens(total)))
                                    }
                                }.font(.caption.monospacedDigit()).padding(6).background(
                                    .regularMaterial, in: RoundedRectangle(cornerRadius: 7)
                                ).allowsHitTesting(false)
                            }
                    }
                }.chartYScale(domain: .automatic(includesZero: true)).chartXSelection(value: $selected)
                    .chartHoverX($selected).chartXAxis {
                        AxisMarks(values: tickDates) { value in
                            AxisValueLabel {
                                if let date = value.as(Date.self) {
                                    Text(TDFormat.shortDate(date, locale: locale)).font(.caption)
                                }
                            }
                        }
                    }.chartYAxis {
                        AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { v in
                            AxisGridLine(stroke: .init(dash: [2, 4]))
                            AxisValueLabel {
                                if let n = v.as(Double.self) {
                                    Text(
                                        snapshot.costVisible
                                            ? TDFormat.axisCurrency(n, locale: locale) : TDFormat.tokens(Int(n))
                                    ).font(.caption)
                                }
                            }
                        }
                    }.frame(minHeight: 135, maxHeight: .infinity).accessibilityLabel(
                        locale.format("Daily trend, %d observations", snapshot.trend.count)
                    )
                    .onExitCommand { selected = nil }
            }
        }.dashboardCard()
    }
}
