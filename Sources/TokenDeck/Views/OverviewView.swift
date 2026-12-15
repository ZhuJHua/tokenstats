import SwiftUI
import TokenDeckCore

struct OverviewView: View {
    let s: DashboardSnapshot
    let store: AppStore
    @Environment(\.locale) private var locale
    @State private var mode = ChartMode.cost
    private var costs: Bool { store.costs(s) }
    private var unit: Granularity {
        (DashboardProjector.calendar().dateComponents([.day], from: s.range.lowerBound, to: s.range.upperBound).day
            ?? 0) > 90
            ? .weekly : .daily
    }

    var body: some View {
        VStack(spacing: 24) {
            metrics
            VStack(spacing: 9) {
                HStack(spacing: 10) {
                    Heading("Usage over time", range: s.range)
                    Spacer(minLength: 0)
                    if mode == .tokens {
                        let hasOther = s.overviewBuckets.contains { $0.usage.unclassifiedTokens > 0 }
                        ChartLegend(
                            labels: [locale.text("Direct input / output"), locale.text("Cached")]
                                + (hasOther ? [locale.text("Other")] : []),
                            colors: [TDColor.accent, TDColor.cache] + (hasOther ? [TDColor.tertiary] : []))
                    }
                    Segments(
                        options: ChartMode.allCases.filter { costs || $0 != .cost }.map { ($0, $0.rawValue) },
                        selection: $mode, title: "Chart mode")
                }
                UsageChart(rows: s.overviewBuckets, unit: unit, costs: costs, snapshot: s, mode: mode)
                    .frame(height: 159)
            }.panel()
            let byCost = store.canRankByCost(s)
            ModelRanking(
                models: Array(s.modelDistribution(byCost: byCost).ranked.prefix(5)),
                byCost: byCost, store: store)
        }.onChange(of: costs, initial: true) {
            if !costs && mode == .cost { mode = .tokens }
        }
    }

    private var metrics: some View {
        let tokens = TDFormat.tokens(s.totals.totalTokens)
        let hit = TDFormat.percent(s.totals.cacheHitPercent)
        let average = s.trendAverage ?? (s.activeDays > 0 ? s.totals.cost.map { $0 / Double(s.activeDays) } : nil)
        let peak = costs ? locale.money(s.peakDayCost) : s.peakDayTokens.map(TDFormat.tokens) ?? "—"
        let note = locale.activeDays(s.activeDays) + " · " + locale.format("Peak %@", peak)
        return GeometryReader { proxy in
            let width = proxy.size.width / 3.14
            HStack(spacing: 0) {
                if costs {
                    Metric(
                        title: "Total cost", value: locale.money(s.totals.cost),
                        note: comparison(s.costDeltaPercent)
                    )
                    .frame(width: width)
                    Metric(
                        title: "Total tokens", value: tokens, note: locale.format("Cache hit %@", hit) + savings
                    )
                    .padding(.leading, 29).frame(width: width * 1.14).overlay(alignment: .leading) { divider }
                    Metric(title: "Daily average", value: locale.money(average), note: note)
                        .padding(.leading, 29).frame(width: width).overlay(alignment: .leading) { divider }
                } else {
                    Metric(title: "Total tokens", value: tokens, note: comparison(s.tokenDeltaPercent)).frame(
                        width: width)
                    Metric(
                        title: "Cache hit", value: hit,
                        note: locale.format("%@ cached tokens", TDFormat.tokens(s.totals.cached))
                    )
                    .padding(.leading, 29).frame(width: width * 1.14).overlay(alignment: .leading) { divider }
                    Metric(
                        title: "Tokens per day",
                        value: s.dailyAvgTokens.map { TDFormat.tokens(Int($0.rounded())) } ?? "—", note: note
                    )
                    .padding(.leading, 29).frame(width: width).overlay(alignment: .leading) { divider }
                }
            }.frame(height: 114)
        }.frame(height: 114).panel(0, horizontal: 24)
    }

    private var divider: some View { TDColor.grid.frame(width: 1) }
    private var savings: String {
        s.estimatedCacheSavings.map { " · " + locale.format("Saved ~%@", locale.money($0)) } ?? ""
    }
    private func comparison(_ delta: Double?) -> String {
        guard let delta else { return locale.text("No full prior period") }
        return locale.format("vs. previous %@", (delta > 0 ? "+" : "") + TDFormat.percent(delta))
    }
}

private struct Metric: View {
    let title: String
    let value: String
    let note: String
    @Environment(\.locale) private var locale
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(locale.text(title)).font(.system(size: 13, weight: .medium)).foregroundStyle(TDColor.secondary)
            Text(value).readout()
            Text(note).font(.system(size: 11.5)).foregroundStyle(TDColor.secondary).minimumScaleFactor(0.75)
        }.lineLimit(1).frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
    }
}
