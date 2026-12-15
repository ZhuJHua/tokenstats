import SwiftUI
import TokenDeckCore

struct ModelRanking: View {
    let models: [ModelSummary]
    let byCost: Bool
    let store: AppStore
    @Environment(\.locale) private var locale
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Heading("Top models")
                Spacer()
                Text(locale.text("Cache hit")).frame(width: 110, alignment: .trailing)
                Text(locale.text(byCost ? "Cost" : "Tokens")).frame(width: 111, alignment: .trailing)
                Text(locale.text("Share")).frame(width: 78, alignment: .trailing)
            }.font(.system(size: 11.5)).foregroundStyle(TDColor.secondary).frame(height: 29)
            if models.isEmpty { EmptyState() }
            ForEach(Array(models.enumerated()), id: \.element.name) { i, model in
                let share = model.fraction(byCost: byCost)
                Button {
                    store.inspection = .model(model)
                } label: {
                    HStack(spacing: 0) {
                        Text((i + 1).formatted()).foregroundStyle(TDColor.tertiary).frame(
                            width: 28, alignment: .leading)
                        Text(L10n.modelDisplayName(model.name, locale: locale)).fontWeight(.medium)
                            .padding(.trailing, 8).frame(width: 195, alignment: .leading)
                        GaugeLine(fraction: share, color: i == 0 ? TDColor.accent : TDColor.slate)
                        Text(TDFormat.percent(model.usage.cacheHitPercent)).foregroundStyle(TDColor.secondary)
                            .font(.system(size: 12)).frame(width: 110, alignment: .trailing)
                        Text(model.usage.metric(costs: byCost, locale: locale)).bold().frame(
                            width: 111, alignment: .trailing)
                        Text(TDFormat.percent(share * 100)).foregroundStyle(TDColor.secondary)
                            .font(.system(size: 12)).frame(width: 78, alignment: .trailing)
                    }.lineLimit(1).frame(height: 29).rowHover()
                }.buttonStyle(.plain).help(model.name)
            }
        }.frame(minHeight: 176, alignment: .top).panel(15)
    }
}

extension ModelSummary {
    func fraction(byCost: Bool) -> Double { byCost ? costShare ?? 0 : tokenShare }
}
