import SwiftUI
import TokenDeckCore

struct TrendsView: View {
    let s: DashboardSnapshot
    @Bindable var store: AppStore
    @Environment(\.locale) private var locale
    private var costs: Bool { store.costs(s) }

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Segments(
                    options: [(Granularity.daily, "Daily"), (.weekly, "Weekly"), (.monthly, "Monthly")],
                    selection: $store.filter.granularity, title: "Group by")
                Spacer()
                Text(locale.format("%d active days", s.activeDays)).foregroundStyle(TDColor.sub)
                if let peak = s.peakDayTokens {
                    Text(locale.format("Peak %@", locale.format("%@ tokens", TDFormat.tokens(peak)))).bold()
                }
            }
            UsageChart(rows: s.ledger, unit: store.filter.granularity, costs: costs, snapshot: s)
            ActivityMap(map: s.heatmap, costs: costs)
            LazyVStack(alignment: .leading, spacing: 12) {
                Heading("Usage ledger", "list.bullet.rectangle")
                HStack {
                    Text(locale.text("Period")).frame(width: 130, alignment: .leading)
                    Text(locale.text("Agent"))
                    Spacer()
                    Text(locale.text("Total tokens")).frame(width: 108, alignment: .trailing)
                    Text(locale.text("Cache hit")).frame(width: 90, alignment: .trailing)
                    if costs { Text(locale.text("Cost")).frame(width: 116, alignment: .trailing) }
                }.font(.callout).foregroundStyle(TDColor.sub)
                if s.ledger.isEmpty { EmptyState() }
                ForEach(s.ledger.reversed(), id: \.date) { row in
                    Divider()
                    HStack {
                        Text(store.filter.granularity.date(row.date, locale: locale)).frame(
                            width: 130, alignment: .leading)
                        Text(row.agentSummary(locale: locale)).foregroundStyle(TDColor.sub)
                        Spacer()
                        Text(TDFormat.tokens(row.usage.totalTokens)).frame(width: 108, alignment: .trailing)
                        Text(TDFormat.percent(row.usage.cacheHitPercent)).foregroundStyle(TDColor.jade)
                            .frame(width: 90, alignment: .trailing)
                        if costs {
                            Text(locale.money(row.usage.cost)).bold().frame(width: 116, alignment: .trailing)
                        }
                    }.help(row.models.joined(separator: "\n"))
                }
            }.panel()
        }
    }
}
