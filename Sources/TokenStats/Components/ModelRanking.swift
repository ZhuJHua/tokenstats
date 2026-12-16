import SwiftUI
import TokenStatsCore

struct ModelRanking: View {
    let models: [ModelSummary]
    let byCost: Bool
    let costs: Bool
    let canRankByCost: Bool
    let hasUnpricedModels: Bool
    @Bindable var store: AppStore
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(spacing: 0) {
            RankingHeader(title: "Top models", store: store, canRankByCost: canRankByCost,
                          showRefresh: costs && hasUnpricedModels)
            HStack(spacing: 0) {
                Text(verbatim: "#").frame(width: 26, alignment: .leading)
                Text(locale.text("Model"))
                Spacer()
                Text(locale.text("Cache hit")).frame(width: 82, alignment: .trailing)
                Text(locale.text("Tokens")).frame(width: 86, alignment: .trailing)
                if costs { Text(locale.text("Cost")).frame(width: 106, alignment: .trailing) }
                Text(locale.text("Share")).frame(width: 68, alignment: .trailing)
            }.font(.system(size: 11.5)).foregroundStyle(TDColor.secondary).frame(height: 29)
            if models.isEmpty { EmptyState() }
            ForEach(Array(models.enumerated()), id: \.element.name) { i, model in
                let share = model.fraction(byCost: byCost)
                Button {
                    store.inspection = .model(model)
                } label: {
                    HStack(spacing: 0) {
                        Text((i + 1).formatted()).foregroundStyle(TDColor.tertiary)
                            .frame(width: 26, alignment: .leading)
                        Text(L10n.modelDisplayName(model.name, locale: locale)).fontWeight(.medium)
                            .minimumScaleFactor(0.8).padding(.trailing, 10).frame(width: 210, alignment: .leading)
                        GaugeLine(fraction: share, color: i == 0 ? TDColor.accent : TDColor.slate)
                        Text(TDFormat.percent(model.usage.cacheHitPercent)).foregroundStyle(TDColor.secondary)
                            .font(.system(size: 12)).frame(width: 82, alignment: .trailing)
                        ModelMetrics(model: model, costs: costs, byCost: byCost)
                        Text(TDFormat.percent(share * 100)).foregroundStyle(TDColor.secondary)
                            .font(.system(size: 12)).frame(width: 68, alignment: .trailing)
                    }.lineLimit(1).frame(height: 29).rowHover()
                }.buttonStyle(.plain).help(model.name)
            }
        }.panel(15)
    }
}
