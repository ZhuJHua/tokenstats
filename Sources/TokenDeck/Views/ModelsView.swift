import SwiftUI
import TokenDeckCore

struct ModelsView: View {
    @Environment(\.locale) private var locale
    let s: DashboardSnapshot
    @Bindable var store: AppStore
    @State private var tokens = false
    private var costs: Bool { s.costVisible && !tokens }
    private var ranked: [ModelSummary] {
        costs ? s.models : s.models.sorted { $0.usage.totalTokens > $1.usage.totalTokens }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Heading(costs ? "Spend ranking" : "Ranked by total tokens")
                Spacer()
                if s.costVisible {
                    Segments(options: [(false, "Cost"), (true, "Token")], selection: $tokens, title: "Rank by")
                }
            }
            ModelRanking(models: ranked, costs: costs) { store.inspection = .model($0) }
            Heading("Model details").padding(.top, 8)
            let columns: [EditorialRow.Column] = [
                .flexible(2.2), .flexible(1), .flexible(1), .flexible(1), .flexible(1.2), .flexible(0.8),
            ]
            VStack(spacing: 0) {
                EditorialRow(columns: columns) {
                    ForEach(["Model", "Input", "Output", "Cache hit", "Cost", "Share"], id: \.self) { key in
                        Text(locale.text(key)).frame(
                            maxWidth: .infinity, alignment: key == "Model" ? .leading : .trailing)
                    }
                }.foregroundStyle(TDColor.sub).padding(.vertical, 8)
                ForEach(ranked, id: \.name) { m in
                    Divider()
                    Button {
                        store.inspection = .model(m)
                    } label: {
                        EditorialRow(columns: columns) {
                            Text(L10n.modelDisplayName(m.name, locale: locale)).frame(
                                maxWidth: .infinity, alignment: .leading)
                            number(TDFormat.tokens(m.usage.input))
                            number(TDFormat.tokens(m.usage.output))
                            number(TDFormat.percent(m.usage.cacheHitPercent))
                            number(s.costVisible ? locale.money(m.usage.cost) : locale.text("Hidden"))
                            number(percent((costs ? m.costShare : m.tokenShare).map { $0 * 100 }))
                        }.padding(.vertical, 10).contentShape(.rect)
                    }.buttonStyle(.plain)
                }
            }.font(.caption.monospaced())
        }
    }
    private func number(_ value: String) -> some View {
        Text(value).frame(maxWidth: .infinity, alignment: .trailing)
    }
}
