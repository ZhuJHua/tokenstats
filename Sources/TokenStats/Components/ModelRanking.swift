import SwiftUI
import TokenStatsCore

struct ModelRanking: View {
    let models: [ModelSummary]
    let byCost: Bool
    let costs: Bool
    let canRankByCost: Bool
    let hasUnpricedModels: Bool
    var totalCount: Int? = nil
    var compactEmpty = false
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
            if models.isEmpty {
                if compactEmpty {
                    Text(locale.text("No usage in this period."))
                        .font(.system(size: 12))
                        .foregroundStyle(TDColor.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                } else {
                    EmptyState()
                }
            }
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
            if let totalCount, totalCount > models.count {
                Hairline().padding(.top, 6)
                HStack {
                    Spacer()
                    Button {
                        store.page = .models
                    } label: {
                        HStack(spacing: 4) {
                            Text(locale.format("View all %d models", totalCount))
                            ToolIcon.chevronRight.frame(width: 11, height: 11).accessibilityHidden(true)
                        }
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(TDColor.accent)
                        .padding(.top, 10)
                    }
                    .buttonStyle(.plain)
                    .interactivePointer()
                }
            }
        }.panel(15)
    }
}
