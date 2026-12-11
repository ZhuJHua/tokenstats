import SwiftUI
import TokenDeckCore

private struct LedgerRow: Identifiable {
    let bucket: UsageBucket
    var id: String { bucket.period }
    var price: Double { bucket.usage.cost ?? -1 }
}
struct TrendsView: View {
    @Environment(\.locale) private var locale
    let s: DashboardSnapshot
    @Bindable var store: AppStore
    @State private var byAgent = false
    @State private var page = 0
    @State private var sort = [KeyPathComparator(\LedgerRow.bucket.date, order: .reverse)]
    private var rows: [LedgerRow] { s.ledger.map(LedgerRow.init).sorted(using: sort) }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Heading(s.costVisible ? "Spend over time" : "Token usage")
                Spacer()
                Segments(
                    options: [(.daily, "Day"), (.weekly, "Week"), (.monthly, "Grain month")],
                    selection: $store.filter.granularity, title: "Group by")
            }
            let agents = Set(s.ledger.flatMap { $0.byAgent.keys }).sorted()
            VStack(alignment: .leading, spacing: 16) {
                if byAgent && !agents.isEmpty {
                    ForEach(agents, id: \.self) { agent in
                        Text(DashboardProjector.agentName(agent)).font(.headline)
                        trend(agent: agent)
                    }
                } else {
                    trend(agent: nil)
                }
            }.dashboardCard().contextMenu {
                Toggle(locale.text("Group by agent"), isOn: $byAgent)
            }
            VStack(alignment: .leading) {
                Heading("Usage ledger").padding(.vertical, 8)
                if rows.isEmpty {
                    EmptyState()
                } else {
                    ledger
                    if rows.count > 35 {
                        HStack {
                            Button(locale.text("Previous")) { page -= 1 }.disabled(page == 0)
                            Text("\(page+1) / \((rows.count+34)/35)").font(.caption.monospacedDigit())
                            Button(locale.text("Next")) { page += 1 }.disabled((page + 1) * 35 >= rows.count)
                        }.padding(8)
                    }
                }
            }
        }.onChange(of: s.rangeLabel) { page = 0 }.onChange(of: s.ledger.count) {
            page = min(page, max(0, (rows.count - 1) / 35))
        }
    }
    private func trend(agent: String?) -> some View {
        let daily = agent == nil && store.filter.granularity == .daily
        return UsageChart(
            buckets: s.ledger, mode: .trend, costs: s.costVisible, monthly: store.filter.granularity == .monthly,
            agent: agent, dailyBudget: daily ? s.dailyBudget : nil, average: daily ? s.trendAverage : nil)
    }
    private var ledger: some View {
        let multiYear =
            s.ledger.first.flatMap { first in
                s.ledger.last.map { !Calendar.current.isDate(first.date, equalTo: $0.date, toGranularity: .year) }
            } ?? false
        return Table(Array(rows.dropFirst(page * 35).prefix(35)), sortOrder: $sort) {
            TableColumn(locale.text("Period"), value: \.bucket.period) {
                Text(
                    store.filter.granularity == .monthly
                        ? TDFormat.monthYear($0.bucket.date, locale: locale)
                        : multiYear
                            ? TDFormat.fullDate($0.bucket.date, locale: locale)
                            : TDFormat.shortDate($0.bucket.date, locale: locale)
                ).font(.caption.monospacedDigit())
            }.width(min: 80, ideal: multiYear ? 115 : 90)
            TableColumn(locale.text("Total tokens"), value: \.bucket.usage.totalTokens) {
                CountCell($0.bucket.usage.totalTokens)
            }
            TableColumn(locale.text("Cache hit"), value: \.bucket.usage.cacheHitPercent) {
                Text(TDFormat.percent($0.bucket.usage.cacheHitPercent)).frame(
                    maxWidth: .infinity, alignment: .trailing)
            }
            TableColumn(locale.text("Cost (USD)"), value: \.price) {
                Text(s.costVisible ? locale.money($0.bucket.usage.cost) : locale.text("Hidden")).font(
                    .caption.monospacedDigit()
                ).frame(maxWidth: .infinity, alignment: .trailing)
            }
        }.font(.caption.monospaced()).tableStyle(.inset(alternatesRowBackgrounds: false)).scrollIndicators(.never)
            .frame(height: CGFloat(min(12, rows.count) * 28 + 40))
    }
}
