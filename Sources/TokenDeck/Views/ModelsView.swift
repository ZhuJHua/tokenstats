import SwiftUI
import TokenDeckCore

private struct ModelRow: Identifiable {
    let m: ModelSummary
    var id: String { m.name }
}
struct ModelsView: View {
    let s: DashboardSnapshot, store: AppStore
    @State private var tokens = false
    private var costs: Bool { s.costVisible && !tokens }
    private func value(_ m: ModelSummary) -> Double {
        costs ? m.usage.cost ?? 0 : Double(m.usage.totalTokens)
    }
    private var ranked: [ModelSummary] { s.models.sorted { value($0) > value($1) } }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Heading("Model comparison", costs ? "Ranked by cost" : "Ranked by total tokens")
                    Spacer()
                    if s.costVisible {
                        Segments(options: [(false, "Cost"), (true, "Total Tokens")], selection: $tokens)
                    }
                }
                if ranked.isEmpty {
                    EmptyState()
                } else {
                    let maximum = ranked.first.map(value) ?? 0
                    ForEach(ranked, id: \.name) { m in
                        Button {
                            store.inspection = .model(m)
                        } label: {
                            HStack {
                                Text(m.name).font(.caption).lineLimit(1).frame(
                                    width: 150, alignment: .leading)
                                Rail(
                                    fraction: maximum > 0 ? value(m) / maximum : 0,
                                    color: TDColor.series(m.name), height: 14)
                                Text(costs ? money(m.usage.cost) : TDFormat.tokens(m.usage.totalTokens))
                                    .numeric(11, .semibold).frame(width: 75, alignment: .trailing)
                            }
                        }.buttonStyle(.plain).help(
                            "\(m.name) · \(m.usage.totalTokens.formatted()) tokens"
                                + (s.costVisible ? " · \(money(m.usage.cost))" : ""))
                    }
                }
            }.card()
            VStack(alignment: .leading) {
                Heading("Model analytics").padding(12)
                Table(
                    s.models.map(ModelRow.init),
                    selection: Binding(
                        get: { if case .model(let m) = store.inspection { m.name } else { nil } },
                        set: { name in
                            if let m = s.models.first(where: { $0.name == name }) {
                                store.inspection = .model(m)
                            }
                        })
                ) {
                    TableColumn("Model") { r in
                        HStack {
                            Circle().fill(TDColor.series(r.id)).frame(width: 7, height: 7)
                            Text(r.id).lineLimit(1)
                        }.help(r.id)
                    }.width(min: 110, ideal: 160)
                    TableColumn("Input") { CountCell($0.m.usage.input) }
                    TableColumn("Output") { CountCell($0.m.usage.output) }
                    TableColumn("Cache read") { CountCell($0.m.usage.cacheRead) }
                    TableColumn("Cache write") { CountCell($0.m.usage.cacheWrite) }
                    TableColumn("Cache hit") { r in
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(TDFormat.percent(r.m.usage.cacheHitPercent)).numeric()
                            Rail(fraction: r.m.usage.cacheHitPercent / 100, color: TDColor.tokenCacheRead)
                        }
                    }
                    TableColumn("$/1M tok") {
                        Text(s.costVisible ? money($0.m.dollarsPerMillion) : "Hidden").numeric()
                    }
                    TableColumn("Pricing") { ProvenancePill(value: $0.m.provenance) }
                }.frame(height: CGFloat(min(12, s.models.count) * 28 + 40))
            }.card(0)
        }
    }
}
