import SwiftUI
import TokenDeckCore

struct OverviewView: View {
    @Environment(\.locale) private var locale
    let s: DashboardSnapshot, store: AppStore
    @SceneStorage("overview.chartMode") private var mode = ChartMode.cost
    @ScaledMetric(relativeTo: .largeTitle) private var metricSize: CGFloat = 36
    private var displayedMode: ChartMode { !s.costVisible && mode == .cost ? .tokens : mode }
    private var rangeTitle: String {
        switch store.filter.timeRange {
        case .today: "Today"
        case .last7d: "7D"
        case .last30d: "30D"
        case .thisMonth: "Month"
        case .allTime: "All"
        case .custom: "Custom"
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(spacing: 0) {
                Divider()
                EditorialRow(
                    columns: [.flexible(1.09), .fixed(1), .flexible(1), .fixed(1), .flexible(1)], spacing: 16,
                    centerVertically: false
                ) {
                    metric(
                        locale.text("Total Cost") + " · " + locale.text(rangeTitle),
                        s.costVisible ? locale.money(s.totals.cost) : locale.text("Hidden")
                    ) {
                        Text(
                            s.costVisible
                                ? s.costDeltaPercent.map {
                                    locale.format(
                                        "%@ vs previous period", ($0 > 0 ? "+" : "") + TDFormat.percent($0))
                                } ?? locale.text("Current period total") : locale.text("Spend hidden"))
                    }
                    Rectangle().fill(TDColor.line).frame(width: 1).accessibilityHidden(true)
                    metric(locale.text("Total Tokens"), TDFormat.tokens(s.totals.totalTokens)) {
                        Text(locale.format("Cache hit %@", TDFormat.percent(s.totals.cacheHitPercent)))
                        if s.costVisible, let saved = s.estimatedCacheSavings {
                            Text(locale.format("Saved ~%@", locale.money(saved)))
                        }
                    }
                    Rectangle().fill(TDColor.line).frame(width: 1).accessibilityHidden(true)
                    Button {
                        store.page = .blocks
                    } label: {
                        metric(locale.text("Current 5h window"), blockValue) {
                            if let b = s.activeBlock {
                                Text(
                                    locale.format(
                                        "%@ left", TDFormat.duration(minutes: b.remainingMinutes, locale: locale))
                                        + (s.costVisible
                                            ? b.costPerHour.map { " · " + locale.format("%@/hr", locale.money($0)) }
                                                ?? "" : ""))
                                Rail(fraction: (b.currentPercentOfLimit ?? 0) / 100, color: TDColor.data)
                            } else {
                                Text(locale.text("No active block"))
                            }
                        }
                    }.buttonStyle(.plain).frame(maxWidth: .infinity, alignment: .leading)
                }.padding(.vertical, 16).fixedSize(horizontal: false, vertical: true)
                Divider()
            }
            VStack(spacing: 16) {
                HStack {
                    Heading("Usage analysis")
                    Spacer()
                    Segments(
                        options: s.costVisible ? [(.cost, "Cost"), (.tokens, "Token"), (.trend, "Trend")] : [(.tokens, "Token"), (.trend, "Trend")],
                        selection: Binding(get: { displayedMode }, set: { mode = $0 }), title: "Chart mode")
                }
                UsageChart(
                    buckets: s.overviewBuckets, mode: displayedMode, costs: s.costVisible,
                    average: overviewIsDaily ? s.trendAverage : nil
                )
                    .dashboardCard()
            }
            VStack(spacing: 12) {
                HStack {
                    Heading(s.costVisible ? "Cost by model" : "Tokens by model")
                    Spacer()
                    Button { store.page = .models } label: {
                        HStack(spacing: 4) { Text(locale.text("View all")); Image(systemName: "arrow.right").accessibilityHidden(true) }
                    }
                        .buttonStyle(.plain).font(.caption)
                }
                ModelRanking(models: s.models, costs: s.costVisible) { store.inspection = .model($0) }
            }
        }
    }
    /// Mirrors `DashboardProjector`: overview buckets are daily for ranges up to 90 days, weekly beyond.
    private var overviewIsDaily: Bool {
        (Calendar.current.dateComponents([.day], from: s.range.lowerBound, to: s.range.upperBound).day ?? 0) <= 90
    }
    private var blockValue: String {
        guard let b = s.activeBlock else { return "—" }
        if let usage = b.currentPercentOfLimit { return percent(usage) }
        return s.costVisible ? locale.money(b.cost) : TDFormat.tokens(b.totalTokens)
    }
    private func metric(_ title: String, _ value: String, @ViewBuilder note: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.callout)
            Text(value).font(.system(size: metricSize, weight: .medium).monospacedDigit()).tracking(-1.4).foregroundStyle(
                TDColor.ink
            ).lineLimit(1).minimumScaleFactor(0.65)
            note().font(.caption.monospacedDigit())
        }.foregroundStyle(TDColor.sub).frame(maxWidth: .infinity, alignment: .leading)
    }
}
