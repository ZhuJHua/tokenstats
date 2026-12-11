import Charts
import SwiftUI
import TokenDeckCore

struct OverviewView: View {
    let s: DashboardSnapshot, store: AppStore
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 9) {
                KPICardView(
                    title: "Total Cost", symbol: "dollarsign.circle",
                    value: s.costVisible ? money(s.totals.cost) : "Hidden",
                    footer: s.costVisible
                        ? s.costDeltaPercent.map { "\(TDFormat.percent($0)) vs previous period" }
                            ?? "No prior comparison" : "Spend hidden"
                ) {
                    if s.costVisible {
                        Chart(Array(s.costSparkline.enumerated()), id: \.offset) { i, c in
                            LineMark(x: .value("Period", i), y: .value("Cost", c)).foregroundStyle(
                                TDColor.tokenCacheRead
                            ).lineStyle(.init(lineWidth: 1.7))
                        }.chartXAxis(.hidden).chartYAxis(.hidden).frame(height: 20).accessibilityHidden(true)
                    }
                }
                KPICardView(
                    title: "Total Tokens", symbol: "cube", value: TDFormat.tokens(s.totals.totalTokens),
                    footer: "Across \(s.activeAgentCount) active agents"
                ) {
                    GeometryReader { g in
                        HStack(spacing: 2) {
                            ForEach(s.totals.split, id: \.0) { _, n, c in
                                Rectangle().fill(c).frame(
                                    width: max(0, g.size.width - 6) * Double(n)
                                        / Double(max(1, s.totals.split.reduce(0) { $0 + $1.1 })))
                            }
                        }
                    }.frame(height: 5).help(
                        s.totals.split.map { "\($0.0): \($0.1.formatted())" }.joined(separator: "\n"))
                }
                KPICardView(
                    title: "Cache Efficiency", symbol: "bolt.fill",
                    value: TDFormat.percent(s.totals.cacheHitPercent), footer: "Cache request hit rate"
                ) {
                    Tag(
                        s.estimatedCacheSavings.map { "~\(money($0)) est. saved" } ?? "Cache hit rate",
                        TDColor.brandAccent, TDColor.accentSoftFill)
                }
                Button {
                    store.page = .blocks
                } label: {
                    KPICardView(
                        title: "Active 5h Block", symbol: "clock",
                        value: percent(s.activeBlock?.currentPercentOfLimit),
                        footer: s.activeBlock.map {
                            "\(TDFormat.duration(minutes: $0.remainingMinutes)) left ↗\n\(burn($0, s.costVisible))"
                        } ?? "No active block"
                    ) {
                        if let b = s.activeBlock {
                            StatusPill(block: b)
                            Rail(fraction: (b.currentPercentOfLimit ?? 0) / 100, color: b.color)
                        }
                    }
                }.buttonStyle(TactileButtonStyle())
            }
            ChartPair(fraction: 1.55 / 2.55) {
                TokenStackedChart(buckets: s.overviewBuckets, costVisible: s.costVisible).card()
                ModelDonutChart(snapshot: s) { store.inspection = .model($0) }
            }
            ChartPair(fraction: 1.22 / 2.22) {
                CostTrendChart(snapshot: s)
                CalendarHeatmapView(heatmap: s.heatmap, showBlocks: store.filter.timeRange == .today)
            }
            HStack {
                Label("Powered by \(store.engine)", systemImage: "terminal")
                Spacer()
                Text("\(s.sessions.count) session records").numeric(10)
            }.font(.caption).foregroundStyle(TDColor.secondaryText)
        }
    }
}
func burn(_ b: BlockSummary, _ costs: Bool) -> String {
    [
        costs ? b.costPerHour.map { money($0) + "/hr" } : nil,
        b.tokensPerMinute.map { TDFormat.tokens(Int($0)) + " tok/min" },
    ].compactMap { $0 }.joined(separator: " · ")
}

/// Measure both cards at their actual column widths so a wrapped legend can grow the row.
private struct ChartPair: Layout {
    let fraction: CGFloat
    private func proposals(_ width: CGFloat) -> [ProposedViewSize] {
        let available = max(0, width - TDSpacing.gap)
        return [fraction, 1 - fraction].map { ProposedViewSize(width: available * $0, height: nil) }
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 760
        let heights = zip(subviews, proposals(width)).map { $0.sizeThatFits($1).height }
        return CGSize(width: width, height: heights.max() ?? 0)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        for (view, size) in zip(subviews, proposals(bounds.width)) {
            view.place(at: CGPoint(x: x, y: bounds.minY), anchor: .topLeading, proposal: size)
            x += (size.width ?? 0) + TDSpacing.gap
        }
    }
}
