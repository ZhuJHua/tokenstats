import SwiftUI
import TokenStatsCore

private struct LedgerEntry: Sendable, Identifiable {
    struct ID: Hashable {
        let date: Date
        let agent: String?
    }
    let date: Date
    let agent: String?
    let usage: UsageAmount
    var id: ID { ID(date: date, agent: agent) }
    var name: String { agent.map(DashboardProjector.agentName) ?? "" }
    var cost: Double { usage.cost ?? -1 }
}

struct TrendsView: View {
    let s: DashboardSnapshot
    @Bindable var store: AppStore
    @Environment(\.locale) private var locale
    @State private var order = KeyPathComparator(\LedgerEntry.date, order: .reverse)
    @State private var groupByAgent = false
    private var costs: Bool { store.costs(s) }

    var body: some View {
        let agents = Set(s.ledger.flatMap { $0.byAgent.keys }).sorted()
        let canGroup = store.filter.agent == nil && agents.count > 1
        let grouped = canGroup && groupByAgent
        let rows = entries(grouped)
        VStack(spacing: 24) {
            VStack(spacing: 9) {
                HStack {
                    Segments(
                        options: [(Granularity.daily, "Day"), (.weekly, "Week"), (.monthly, "Grain month")],
                        selection: $store.filter.granularity, title: "Group by", compact: false)
                    Spacer()
                    if grouped {
                        let hasOther = rows.contains { $0.agent == nil && ($0.usage.totalTokens > 0 || $0.cost > 0) }
                        let legend = ChartLegend(
                            labels: agents.map(DashboardProjector.agentName) + (hasOther ? [locale.text("Other")] : []),
                            colors: agents.indices.map(TDColor.agent) + (hasOther ? [TDColor.tertiary] : []))
                        ViewThatFits(in: .horizontal) {
                            legend.fixedSize()
                            ScrollView(.horizontal) { legend }.scrollIndicators(.never)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer()
                    } else if costs {
                        CompositeLegend(average: store.filter.granularity == .daily ? s.trendAverage : nil)
                        if canGroup { Spacer() }
                    }
                    if canGroup {
                        Toggle(locale.text("Group by agent"), isOn: $groupByAgent)
                            .toggleStyle(.switch).controlSize(.small).font(.system(size: 12))
                            .foregroundStyle(TDColor.secondary).fixedSize()
                    }
                }
                UsageChart(
                    rows: s.ledger, unit: store.filter.granularity, costs: costs, snapshot: s,
                    agents: grouped ? agents : [], byCost: store.ranksByCost(s)
                )
                .frame(height: 180)
            }.panel()
            VStack(spacing: 10) {
                Heading("Usage ledger", range: s.range, trailing: true)
                Ledger(
                    rows: rows.sorted(using: order), id: \.id, columns: columns(grouped), order: $order
                )
            }.panel()
        }.padding(.bottom, 32)
            .onChange(of: canGroup) { if !canGroup { groupByAgent = false } }
            .onChange(of: grouped) {
                if !grouped && order.keyPath == \LedgerEntry.name {
                    order = KeyPathComparator(\LedgerEntry.date, order: .reverse)
                }
            }
            .onChange(of: costs, initial: true) {
                if !costs && order.keyPath == \LedgerEntry.cost {
                    order = KeyPathComparator(\LedgerEntry.date, order: .reverse)
                }
            }
    }

    private func entries(_ grouped: Bool) -> [LedgerEntry] {
        s.ledger.flatMap { bucket -> [LedgerEntry] in
            if !grouped || bucket.byAgent.isEmpty {
                return [LedgerEntry(date: bucket.date, agent: nil, usage: bucket.usage)]
            }
            var rows = bucket.byAgent.sorted { $0.key < $1.key }.map {
                LedgerEntry(date: bucket.date, agent: $0.key, usage: $0.value)
            }
            if let remainder = bucket.unattributedUsage {
                rows.append(LedgerEntry(date: bucket.date, agent: nil, usage: remainder))
            }
            return rows
        }
    }

    private func columns(_ grouped: Bool) -> [LedgerColumn<LedgerEntry>] {
        let unit = store.filter.granularity
        var columns: [LedgerColumn<LedgerEntry>] = [
            .init("Date", 135, \.date) { unit.date($0.date, locale: $1) }
        ]
        if grouped {
            columns.append(.init("Agent", 122, \.name) { $0.agent == nil ? $1.text("Other") : $0.name })
        }
        columns += [
            .init("Input / Output", 155, \.usage.direct) { row, _ in row.usage.ioLabel },
            .init("Cached", 100, \.usage.cached) { row, _ in TDFormat.tokens(row.usage.cached) },
            .init("Cache hit", 100, \.usage.cacheHitPercent) { row, _ in
                TDFormat.percent(row.usage.cacheHitPercent)
            },
            .init("Tokens", 100, \.usage.totalTokens) { row, _ in TDFormat.tokens(row.usage.totalTokens) },
        ]
        if costs { columns.append(.init("Cost", 110, \.cost) { $1.money($0.usage.cost) }) }
        return columns
    }
}
