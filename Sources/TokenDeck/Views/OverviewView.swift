import Charts
import SwiftUI
import TokenDeckCore

struct OverviewView: View {
    @Environment(\.locale) private var locale
    let s: DashboardSnapshot, store: AppStore
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Grid(horizontalSpacing: 12, verticalSpacing: 12) {
                GridRow {
                    KPICardView(
                        title: "Total Cost", symbol: "dollarsign.circle",
                        value: s.costVisible ? locale.money(s.totals.cost) : "Hidden",
                        footer: s.costVisible
                            ? s.costDeltaPercent.map {
                                locale.format("%@ vs previous period", TDFormat.percent($0))
                            }
                                ?? "No prior comparison" : "Spend hidden"
                    ) {
                        if s.costVisible {
                            Chart(Array(s.costSparkline.enumerated()), id: \.offset) { i, c in
                                LineMark(x: .value(locale.text("Period"), i), y: .value(locale.text("Cost"), c))
                                    .foregroundStyle(
                                        TDColor.tokenCacheRead
                                    ).lineStyle(.init(lineWidth: 1.7))
                            }.chartXAxis(.hidden).chartYAxis(.hidden).frame(height: 20).accessibilityHidden(true)
                        }
                    }
                    KPICardView(
                        title: "Total Tokens", symbol: "cube", value: TDFormat.tokens(s.totals.totalTokens),
                        footer: locale.format("Across %d active agents", s.activeAgentCount)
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
                            s.totals.split.map {
                                "\(locale.text($0.0)): \($0.1.formatted(.number.locale(locale)))"
                            }.joined(separator: "\n"))
                    }
                    KPICardView(
                        title: "Cache Efficiency", symbol: "bolt.fill",
                        value: TDFormat.percent(s.totals.cacheHitPercent), footer: "Cache request hit rate"
                    ) {
                        Tag(
                            s.estimatedCacheSavings.map { locale.format("Estimated savings %@", locale.money($0)) }
                                ?? "Cache hit rate",
                            TDColor.brandAccent, TDColor.accentSoftFill)
                    }
                    Button {
                        store.page = .blocks
                    } label: {
                        KPICardView(
                            title: "Active 5h Block", symbol: "clock",
                            value: percent(s.activeBlock?.currentPercentOfLimit),
                            footer: s.activeBlock.map {
                                locale.format(
                                    "%@ left", TDFormat.duration(minutes: $0.remainingMinutes, locale: locale))
                            } ?? "No active block"
                        ) {
                            if let b = s.activeBlock {
                                StatusPill(block: b)
                                Rail(fraction: (b.currentPercentOfLimit ?? 0) / 100, color: b.color)
                            }
                        }
                    }.buttonStyle(TactileButtonStyle())
                }
            }
            ChartPair(fraction: 0.58) {
                TokenStackedChart(buckets: s.overviewBuckets, costVisible: s.costVisible).dashboardCard()
                ModelDonutChart(snapshot: s) { store.inspection = .model($0) }
            }
            ChartPair(fraction: 0.55) {
                CostTrendChart(snapshot: s)
                CalendarHeatmapView(heatmap: s.heatmap, showBlocks: store.filter.timeRange == .today)
            }
            HStack {
                Label(locale.format("Powered by %@", store.engine(locale: locale)), systemImage: "terminal")
                Spacer()
                Text(locale.format("%d session records", s.sessions.count)).font(.caption.monospacedDigit())
            }.font(.caption).foregroundStyle(.secondary)
        }
    }
}
func burn(_ b: BlockSummary, _ costs: Bool, locale: Locale) -> String {
    [
        costs ? b.costPerHour.map { locale.format("%@/hr", locale.money($0)) } : nil,
        b.tokensPerMinute.map { locale.format("%@ tok/min", TDFormat.tokens(Int($0))) },
    ].compactMap { $0 }.joined(separator: " · ")
}

/// Measure both cards at their actual column widths, stacking vertically when narrow.
private struct ChartPair: Layout {
    let fraction: CGFloat
    private let minColumnWidth: CGFloat = 220
    private func isStacked(_ width: CGFloat) -> Bool {
        max(0, width - TDSpacing.gap) * min(fraction, 1 - fraction) < minColumnWidth
    }
    private func proposals(_ width: CGFloat) -> [ProposedViewSize] {
        if isStacked(width) { return [ProposedViewSize(width: width, height: nil), ProposedViewSize(width: width, height: nil)] }
        let available = max(0, width - TDSpacing.gap)
        return [fraction, 1 - fraction].map { ProposedViewSize(width: available * $0, height: nil) }
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 760
        let heights = zip(subviews, proposals(width)).map { $0.sizeThatFits($1).height }
        if isStacked(width) {
            let total = heights.reduce(0, +) + TDSpacing.gap * CGFloat(max(0, heights.count - 1))
            return CGSize(width: width, height: total)
        }
        return CGSize(width: width, height: heights.max() ?? 0)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        if isStacked(bounds.width) {
            var y = bounds.minY
            for view in subviews {
                let size = view.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil))
                view.place(
                    at: CGPoint(x: bounds.minX, y: y), anchor: .topLeading,
                    proposal: ProposedViewSize(width: bounds.width, height: size.height))
                y += size.height + TDSpacing.gap
            }
            return
        }
        var x = bounds.minX
        for (view, size) in zip(subviews, proposals(bounds.width)) {
            view.place(
                at: CGPoint(x: x, y: bounds.minY), anchor: .topLeading,
                proposal: ProposedViewSize(width: size.width, height: bounds.height))
            x += (size.width ?? 0) + TDSpacing.gap
        }
    }
}
