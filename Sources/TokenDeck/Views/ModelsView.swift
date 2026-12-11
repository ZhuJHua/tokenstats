import SwiftUI
import TokenDeckCore

private struct ModelRow: Identifiable {
    let m: ModelSummary
    var id: String { m.name }
}
struct ModelsView: View {
    @Environment(\.locale) private var locale
    let s: DashboardSnapshot
    @Bindable var store: AppStore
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
                        Segments(
                            options: [(false, "Cost"), (true, "Total Tokens")], selection: $tokens,
                            title: "Rank by")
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
                                Text(L10n.modelDisplayName(m.name, locale: locale)).font(.caption).lineLimit(1)
                                    .frame(
                                        width: 150, alignment: .leading)
                                Rail(
                                    fraction: maximum > 0 ? value(m) / maximum : 0,
                                    color: TDColor.modelColor(for: m), height: 14)
                                Text(costs ? locale.money(m.usage.cost) : TDFormat.tokens(m.usage.totalTokens))
                                    .font(.caption.monospacedDigit()).frame(width: 75, alignment: .trailing)
                            }
                        }.buttonStyle(.plain).help(
                            locale.format(
                                "%@ · %@ tokens", L10n.modelDisplayName(m.name, locale: locale),
                                m.usage.totalTokens.formatted(.number.locale(locale)))
                                + (s.costVisible ? " · \(locale.money(m.usage.cost))" : ""))
                    }
                }
            }.dashboardCard()
            VStack(alignment: .leading) {
                Heading("Model analytics").padding(12)
                Table(
                    s.models.map(ModelRow.init),
                    selection: $store.selectedModelID
                ) {
                    TableColumn(locale.text("Model")) { r in
                        HStack {
                            Circle().fill(TDColor.modelColor(for: r.m)).frame(width: 7, height: 7)
                            Text(L10n.modelDisplayName(r.id, locale: locale)).lineLimit(1)
                        }.help(L10n.modelDisplayName(r.id, locale: locale))
                    }.width(min: 110, ideal: 160)
                    TableColumn(locale.text("Input")) { CountCell($0.m.usage.input) }
                    TableColumn(locale.text("Output")) { CountCell($0.m.usage.output) }
                    TableColumn(locale.text("Cache read")) { CountCell($0.m.usage.cacheRead) }
                    TableColumn(locale.text("Cache write")) { CountCell($0.m.usage.cacheWrite) }
                    TableColumn(locale.text("Cache hit")) { r in
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(TDFormat.percent(r.m.usage.cacheHitPercent)).font(.caption.monospacedDigit())
                            Rail(fraction: r.m.usage.cacheHitPercent / 100, color: TDColor.tokenCacheRead)
                        }
                    }
                    TableColumn(locale.text("$/1M tok")) {
                        Text(s.costVisible ? locale.money($0.m.dollarsPerMillion) : locale.text("Hidden")).font(
                            .caption.monospacedDigit())
                    }
                    TableColumn(locale.text("Pricing")) { ProvenancePill(value: $0.m.provenance) }
                }.frame(height: CGFloat(min(12, s.models.count) * 28 + 40))
            }.dashboardCard(0)
        }
    }
}
