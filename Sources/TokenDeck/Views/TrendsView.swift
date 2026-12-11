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
    let models: [String]
    @State private var show = false
    var body: some View {
        Button("\(models.count)") { show.toggle() }.buttonStyle(.plain).numeric().onHover { show = $0 }
            .popover(isPresented: $show) { Text(models.joined(separator: "\n")).padding(10) }
    }
}
struct TrendsView: View {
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
                    selection: $store.filter.granularity)
                Spacer()
                Toggle("Group by agent", isOn: $byAgent).toggleStyle(.switch).controlSize(.small)
            }
            TokenStackedChart(
                buckets: s.ledger, costVisible: s.costVisible, byAgent: byAgent, height: 230,
                title: "\(store.filter.granularity.rawValue.capitalized) token usage"
            ).card()
            VStack(alignment: .leading) {
                Heading("Usage ledger").padding(12)
                if rows.isEmpty {
                    EmptyState()
                } else {
                    ledger
                    if rows.count > 35 {
                        HStack {
                            Button("Previous") { page -= 1 }.disabled(page == 0)
                            Text("\(page+1) / \((rows.count+34)/35)").numeric()
                            Button("Next") { page += 1 }.disabled((page + 1) * 35 >= rows.count)
                        }.padding(8)
                    }
                }
            }.card(0)
        }.onChange(of: s.rangeLabel) { page = 0 }.onChange(of: s.ledger.count) {
            page = min(page, max(0, (rows.count - 1) / 35))
        }
    }
    private var ledger: some View {
        Table(Array(rows.dropFirst(page * 35).prefix(35)), sortOrder: $sort) {
            TableColumn("Period", value: \.bucket.period) { Text($0.id).numeric() }.width(min: 70, ideal: 90)
            TableColumn("Agent", value: \.bucket.agentLabel) { Tag($0.bucket.agentLabel) }
            TableColumn("Models", value: \.models) { ModelList(models: $0.bucket.models) }
            TableColumn("Input", value: \.bucket.usage.input) { CountCell($0.bucket.usage.input) }
            TableColumn("Output", value: \.bucket.usage.output) { CountCell($0.bucket.usage.output) }
            TableColumn("Cache create", value: \.bucket.usage.cacheWrite) {
                CountCell($0.bucket.usage.cacheWrite)
            }
            TableColumn("Cache read", value: \.bucket.usage.cacheRead) {
                CountCell($0.bucket.usage.cacheRead)
            }
            TableColumn("Total tokens", value: \.bucket.usage.totalTokens) {
                CountCell($0.bucket.usage.totalTokens)
            }
            TableColumn("Cost (USD)", value: \.price) {
                Text(s.costVisible ? money($0.bucket.usage.cost) : "Hidden").numeric()
            }
            TableColumn("Pricing", value: \.pricing) { ProvenancePill(value: $0.bucket.provenance) }
        }.frame(height: CGFloat(min(12, rows.count) * 28 + 40))
    }
}
