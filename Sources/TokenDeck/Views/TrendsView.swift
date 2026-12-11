import SwiftUI
import TokenDeckCore

private struct LedgerRow: Identifiable {
    let bucket: UsageBucket
    var id: String { bucket.period }
    var models: Int { bucket.models.count }
    var price: Double { bucket.usage.cost ?? -1 }
    var pricing: Int { bucket.provenance.rawValue }
}
private struct ModelList: View {
    @Environment(\.locale) private var locale
    let models: [String]
    @State private var show = false
    var body: some View {
        Button("\(models.count)") { show.toggle() }.buttonStyle(.plain).font(.caption.monospacedDigit()).onHover {
            show = $0
        }
        .accessibilityLabel(locale.format("Show %d models", models.count))
        .popover(isPresented: $show) { Text(models.joined(separator: "\n")).padding(10) }
    }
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
                Segments(
                    options: [(.daily, "Daily"), (.weekly, "Weekly"), (.monthly, "Monthly")],
                    selection: $store.filter.granularity, title: "Period")
                Spacer()
                Toggle(locale.text("Group by agent"), isOn: $byAgent).toggleStyle(.switch).controlSize(.small)
            }
            TokenStackedChart(
                buckets: s.ledger, costVisible: s.costVisible, byAgent: byAgent,
                monthly: store.filter.granularity == .monthly, height: 230,
                title: locale.format("%@ token usage", locale.text(store.filter.granularity.rawValue.capitalized))
            ).dashboardCard()
            VStack(alignment: .leading) {
                Heading("Usage ledger").padding(12)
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
            }.dashboardCard(0)
        }.onChange(of: s.rangeLabel) { page = 0 }.onChange(of: s.ledger.count) {
            page = min(page, max(0, (rows.count - 1) / 35))
        }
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
            TableColumn(locale.text("Agent"), value: \.bucket.agentLabel) { row in
                Tag(row.bucket.agentSummary(locale: locale))
            }
            TableColumn(locale.text("Model count"), value: \.models) { ModelList(models: $0.bucket.models) }
            TableColumn(locale.text("Input"), value: \.bucket.usage.input) { CountCell($0.bucket.usage.input) }
            TableColumn(locale.text("Output"), value: \.bucket.usage.output) { CountCell($0.bucket.usage.output) }
            TableColumn(locale.text("Cache create"), value: \.bucket.usage.cacheWrite) {
                CountCell($0.bucket.usage.cacheWrite)
            }
            TableColumn(locale.text("Cache read"), value: \.bucket.usage.cacheRead) {
                CountCell($0.bucket.usage.cacheRead)
            }
            TableColumn(locale.text("Total tokens"), value: \.bucket.usage.totalTokens) {
                CountCell($0.bucket.usage.totalTokens)
            }
            TableColumn(locale.text("Cost (USD)"), value: \.price) {
                Text(s.costVisible ? locale.money($0.bucket.usage.cost) : locale.text("Hidden")).font(
                    .caption.monospacedDigit())
            }
            TableColumn(locale.text("Pricing"), value: \.pricing) { ProvenancePill(value: $0.bucket.provenance) }
        }.frame(height: CGFloat(min(12, rows.count) * 28 + 40))
    }
}
