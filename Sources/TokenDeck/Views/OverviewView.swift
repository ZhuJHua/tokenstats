import SwiftUI
import TokenDeckCore

struct OverviewView: View {
    let s: DashboardSnapshot
    let store: AppStore
    @Environment(\.locale) private var locale
    private var costs: Bool { store.costs(s) }
    private var unit: Granularity {
        (Calendar.current.dateComponents([.day], from: s.range.lowerBound, to: s.range.upperBound).day ?? 0) > 90
            ? .weekly : .daily
    }

    var body: some View {
        VStack(spacing: 16) {
            HStack(alignment: .top, spacing: 20) {
                if costs {
                    Metric(
                        title: "Total cost", icon: "creditcard", value: locale.money(s.totals.cost),
                        note: comparison(s.costDeltaPercent), color: Color(red: 0.79, green: 0.77, blue: 1))
                }
                Metric(
                    title: "Total tokens", icon: "hexagon", value: TDFormat.tokens(s.totals.totalTokens),
                    note: comparison(s.tokenDeltaPercent), color: .cyan)
                Metric(
                    title: "Cache hit rate", icon: "bolt.fill", value: TDFormat.percent(s.totals.cacheHitPercent),
                    note: savings, color: .mint)
                if !costs {
                    Metric(
                        title: "Daily Avg Tokens", icon: "calendar",
                        value: s.dailyAvgTokens.map { TDFormat.tokens(Int($0)) } ?? "—",
                        note: locale.format("%d active days", s.activeDays), color: .yellow)
                }
            }.padding(22).background(
                LinearGradient(
                    colors: [
                        TDColor.rail, Color(red: 0.20, green: 0.19, blue: 0.42),
                        Color(red: 0.09, green: 0.27, blue: 0.33),
                    ], startPoint: .topLeading, endPoint: .bottomTrailing),
                in: .rect(cornerRadius: 20))
            HStack(alignment: .top, spacing: 16) {
                UsageChart(rows: s.overviewBuckets, unit: unit, costs: costs, snapshot: s)
                VStack(alignment: .leading, spacing: 20) {
                    TokenMix(usage: s.totals)
                    Spacer(minLength: 0)
                    Divider()
                    VStack(alignment: .leading, spacing: 9) {
                        Label(locale.format("Across %d active agents", s.activeAgentCount), systemImage: "cpu")
                        Label(locale.format("%d active days", s.activeDays), systemImage: "calendar")
                    }
                    .foregroundStyle(TDColor.sub).font(.callout)
                }.frame(maxHeight: .infinity, alignment: .topLeading).panel()
                    .frame(minWidth: 284, idealWidth: 310, maxWidth: 334)
            }.fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Heading("Top models", "square.stack.3d.up")
                    Spacer()
                    Button(locale.text("View all"), systemImage: "arrow.right") { store.page = .models }
                        .buttonStyle(.plain).foregroundStyle(TDColor.iris)
                }
                ModelRanking(models: Array(s.models.prefix(4)), costs: costs, store: store)
            }.panel()
            ActivityMap(map: s.heatmap, costs: costs)
        }
    }
    private var savings: String {
        if costs, let saved = s.estimatedCacheSavings {
            return locale.format("Estimated savings %@", locale.money(saved))
        }
        return locale.text("Cache read") + "  " + TDFormat.tokens(s.totals.cacheRead)
    }
    private func comparison(_ delta: Double?) -> String {
        guard let delta else { return locale.text("No prior comparison") }
        return locale.format("%@ vs previous period", (delta > 0 ? "+" : "") + TDFormat.percent(delta))
    }
}

private struct Metric: View {
    let title: String
    let icon: String
    let value: String
    let note: String
    let color: Color
    @Environment(\.locale) private var locale
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Label(locale.text(title), systemImage: icon).font(.headline).foregroundStyle(color)
            Text(value).readout().foregroundStyle(.white)
            Text(note).font(.callout).foregroundStyle(.white.opacity(0.82)).fixedSize(
                horizontal: false, vertical: true)
        }.frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
    }
}
