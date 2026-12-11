import Charts
import SwiftUI
import TokenDeckCore

struct CostTrendChart: View {
    let snapshot: DashboardSnapshot
    @State private var budget = false
    @State private var selected: Date?
    private func metric(_ n: Double) -> String { snapshot.costVisible ? money(n) : TDFormat.tokens(Int(n)) }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Heading(
                    snapshot.costVisible ? "Cost trend" : "Token trend",
                    snapshot.costVisible ? "Daily spend over time" : "Daily token usage")
                Spacer()
                if let mean = snapshot.trendAverage {
                    Button("┄ Avg \(metric(mean))/d") { budget.toggle() }.buttonStyle(.plain).numeric(10)
                        .help("Show or hide the daily budget")
                }
            }
            if snapshot.trend.isEmpty {
                EmptyState()
            } else {
                Chart {
                    ForEach(snapshot.trend, id: \.date) { pt in
                        AreaMark(x: .value("Date", pt.date), y: .value("Usage", pt.value))
                            .interpolationMethod(.catmullRom).foregroundStyle(
                                LinearGradient(
                                    colors: [
                                        TDColor.tokenInput.opacity(0.30), TDColor.tokenInput.opacity(0.015),
                                    ], startPoint: .top, endPoint: .bottom))
                        LineMark(x: .value("Date", pt.date), y: .value("Usage", pt.value))
                            .interpolationMethod(.catmullRom).lineStyle(.init(lineWidth: 2.3))
                            .foregroundStyle(TDColor.tokenInput)
                        PointMark(x: .value("Date", pt.date), y: .value("Usage", pt.value)).symbolSize(20)
                            .foregroundStyle(TDColor.tokenInput)
                    }
                    if let mean = snapshot.trendAverage {
                        RuleMark(y: .value("Average", mean)).lineStyle(.init(dash: [4, 4])).foregroundStyle(
                            TDColor.secondaryText.opacity(0.7))
                    }
                    if budget, let limit = snapshot.dailyBudget {
                        RuleMark(y: .value("Budget", limit)).lineStyle(.init(dash: [3, 3])).foregroundStyle(
                            TDColor.tokenCacheWrite)
                    }
                    if let selected,
                        let p = snapshot.trend.min(by: {
                            abs($0.date.timeIntervalSince(selected))
                                < abs($1.date.timeIntervalSince(selected))
                        })
                    {
                        RuleMark(x: .value("Date", p.date)).foregroundStyle(TDColor.secondaryText).annotation(
                            position: .overlay,
                            overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))
                        ) {
                            VStack {
                                Text(p.date.formatted(date: .abbreviated, time: .omitted))
                                Text(metric(p.value))
                                if snapshot.costVisible, let total = p.totalTokens {
                                    Text("\(TDFormat.tokens(total)) tok")
                                }
                            }.numeric(10).padding(6).background(
                                .regularMaterial, in: RoundedRectangle(cornerRadius: 7))
                        }
                    }
                }.chartXSelection(value: $selected).chartHoverX($selected).chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 5)) {
                        AxisValueLabel(format: .dateTime.month().day()).font(TDTypography.mono(9))
                    }
                }.chartYAxis {
                    AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { v in
                        AxisGridLine(stroke: .init(dash: [2, 4]))
                        AxisValueLabel { if let n = v.as(Double.self) { Text(metric(n)).numeric(9) } }
                    }
                }.frame(height: 123).accessibilityLabel("Daily trend, \(snapshot.trend.count) observations")
                    .onExitCommand { selected = nil }
            }
        }.card()
    }
}
