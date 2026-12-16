import SwiftUI
import TokenStatsCore

struct OverviewView: View {
    let s: DashboardSnapshot
    let store: AppStore
    @Environment(\.locale) private var locale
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
                    if costs { CompositeLegend(average: unit == .daily ? s.trendAverage : nil) }
                }
                UsageChart(rows: s.overviewBuckets, unit: unit, costs: costs, snapshot: s)
                    .frame(height: 159)
            }.panel()
            let byCost = store.ranksByCost(s)
            ModelRanking(
                models: Array(s.modelDistribution(byCost: byCost).ranked.prefix(5)),
                byCost: byCost, costs: costs, canRankByCost: store.canRankByCost(s),
                hasUnpricedModels: s.models.contains(where: \.hasUnpricedUsage), store: store)
        }
    }

    private var metrics: some View {
        let tokens = TDFormat.tokens(s.totals.totalTokens)
        let hit = TDFormat.percent(s.totals.cacheHitPercent)
        let average = s.trendAverage ?? (s.activeDays > 0 ? s.totals.cost.map { $0 / Double(s.activeDays) } : nil)
        let days = locale.activeDays(s.activeDays) + " · "
        return MetricStrip {
            if costs {
                Metric(
                    title: "Total cost", value: locale.money(s.totals.cost),
                    note: comparison(s.costDeltaPercent))
                Metric(
                    title: "Total tokens", value: tokens,
                    note: locale.format("Cache hit %@", hit) + savings)
                Metric(
                    title: "Daily average", value: locale.money(average),
                    note: days + locale.format("Peak %@", locale.money(s.peakDayCost)))
            } else {
                Metric(title: "Total tokens", value: tokens, note: comparison(s.tokenDeltaPercent))
                Metric(
                    title: "Cache hit", value: hit,
                    note: locale.format("%@ cached tokens", TDFormat.tokens(s.totals.cached)))
            }
            Metric(
                title: "Tokens per day",
                value: s.dailyAvgTokens.map { TDFormat.tokens(Int($0.rounded())) } ?? "—",
                note: days + locale.format("Peak %@", s.peakDayTokens.map(TDFormat.tokens) ?? "—"))
        }
        .background(MetricDividers(count: costs ? 4 : 3).fill(TDColor.grid))
        .panel(0, horizontal: 24)
    }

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
                .lineLimit(1).minimumScaleFactor(0.72)
            Text(value).readout(minimumScale: 0.72)
            Text(note).font(.system(size: 11.5)).foregroundStyle(TDColor.secondary)
                .minimumScaleFactor(0.72).lineLimit(2).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct MetricStrip: Layout {
    // Use the same rounded boundaries for measurement, placement and 1 pt dividers.
    static func edges(width: CGFloat, count: Int) -> [CGFloat] {
        if count == 4 && width < 680 { return [0, (width / 2).rounded(), width] }
        let unit = width / (CGFloat(count) + 0.2)
        return [0, unit.rounded()] + (2..<count).map { (unit * (CGFloat($0) + 0.2)).rounded() } + [width]
    }

    private func columns(width: CGFloat, count: Int) -> [CGRect] {
        let edges = Self.edges(width: width, count: count)
        let inset = min(14, width / 60)
        return (0..<(edges.count - 1)).map { index in
            let left = edges[index] + (index == 0 ? 0 : inset)
            let right = edges[index + 1] - (index == edges.count - 2 ? 0 : inset)
            return CGRect(x: left, y: 0, width: max(0, right - left), height: 0)
        }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? 680
        let columns = columns(width: width, count: subviews.count)
        let height = subviews.enumerated().map { index, view in
            view.sizeThatFits(.init(width: columns[index % columns.count].width, height: nil)).height
        }.max() ?? 0
        return CGSize(width: width, height: height * CGFloat(subviews.count / columns.count))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let columns = columns(width: bounds.width, count: subviews.count)
        let height = bounds.height / CGFloat(subviews.count / columns.count)
        for (index, view) in subviews.enumerated() {
            let column = columns[index % columns.count]
            let y = bounds.minY + CGFloat(index / columns.count) * height
            view.place(at: CGPoint(x: bounds.minX + column.minX, y: y),
                       proposal: .init(width: column.width, height: nil))
        }
    }
}

private struct MetricDividers: Shape {
    let count: Int

    func path(in rect: CGRect) -> Path {
        let edges = MetricStrip.edges(width: rect.width, count: count)
        var path = Path()
        for edge in edges.dropFirst().dropLast() {
            path.addRect(CGRect(x: rect.minX + edge, y: rect.minY, width: 1, height: rect.height))
        }
        if edges.count - 1 < count {
            path.addRect(CGRect(x: rect.minX, y: rect.midY, width: rect.width, height: 1))
        }
        return path
    }
}
