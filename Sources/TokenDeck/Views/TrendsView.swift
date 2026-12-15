import SwiftUI
import TokenDeckCore

struct TrendsView: View {
    let s: DashboardSnapshot
    @Bindable var store: AppStore
    @Environment(\.locale) private var locale
    @State private var order = KeyPathComparator(\UsageBucket.date, order: .reverse)
    @State private var groupByAgent = false
    private var costs: Bool { store.costs(s) }

    var body: some View {
        let agents = Set(s.ledger.flatMap { $0.byAgent.keys }).sorted()
        let canGroup = store.filter.agent == nil && agents.count > 1
        VStack(spacing: 16) {
            HStack {
                Segments(
                    options: [(Granularity.daily, "Daily"), (.weekly, "Weekly"), (.monthly, "Monthly")],
                    selection: $store.filter.granularity, title: "Group by")
                if canGroup {
                    Toggle(locale.text("Group by agent"), isOn: $groupByAgent)
                        .toggleStyle(.switch).controlSize(.small).padding(.leading, 8)
                }
                Spacer()
                Text(locale.activeDays(s.activeDays)).foregroundStyle(TDColor.sub)
                if let peak = s.peakDayTokens {
                    Text(locale.format("Peak %@", locale.format("%@ tokens", TDFormat.tokens(peak)))).bold()
                }
            }
            UsageChart(
                rows: s.ledger, unit: store.filter.granularity, costs: costs, snapshot: s,
                agents: canGroup && groupByAgent ? agents : [])
            ActivityMap(map: s.heatmap, costs: costs)
            LazyVStack(alignment: .leading, spacing: 12) {
                Heading("Usage ledger", "list.bullet.rectangle")
                HStack {
                    sortHeader("Period", comparator: KeyPathComparator(\.date)).frame(
                        width: 130, alignment: .leading)
                    Text(locale.text("Agent"))
                    Spacer()
                    sortHeader("Total tokens", comparator: KeyPathComparator(\.usage.totalTokens)).frame(
                        width: 108, alignment: .trailing)
                    sortHeader("Cache hit", comparator: KeyPathComparator(\.usage.cacheHitPercent)).frame(
                        width: 90, alignment: .trailing)
                    if costs {
                        sortHeader("Cost", comparator: KeyPathComparator(\.usage.cost)).frame(
                            width: 116, alignment: .trailing)
                    }
                }.font(.callout).foregroundStyle(TDColor.sub)
                if s.ledger.isEmpty { EmptyState() }
                ForEach(s.ledger.sorted(using: order), id: \.date) { row in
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
        .onChange(of: canGroup) {
            if !canGroup { groupByAgent = false }
        }
        .onChange(of: costs, initial: true) {
            if !costs && order.keyPath == \UsageBucket.usage.cost {
                order = KeyPathComparator(\UsageBucket.date, order: .reverse)
            }
        }
    }

    private func sortHeader(_ title: String, comparator: KeyPathComparator<UsageBucket>) -> some View {
        let active = order.keyPath == comparator.keyPath
        let ascending = order.order == .forward
        return Button {
            var next = comparator
            next.order = active && !ascending ? .forward : .reverse
            order = next
        } label: {
            HStack(spacing: 4) {
                Text(locale.text(title))
                if active { Image(systemName: ascending ? "chevron.up" : "chevron.down").font(.caption) }
            }
        }.buttonStyle(.plain).foregroundStyle(active ? TDColor.iris : TDColor.sub)
    }
}
