import SwiftUI
import TokenDeckCore

struct ModelRanking: View {
    let models: [ModelSummary]
    let costs: Bool
    let byCost: Bool
    let store: AppStore
    @Environment(\.locale) private var locale

    var body: some View {
        if models.isEmpty {
            EmptyState()
        } else {
            HStack {
                Text(locale.text("Model"))
                Spacer()
                Text(locale.text("Cache hit")).frame(width: 76, alignment: .trailing)
                Text(locale.text("Total tokens")).frame(width: 92, alignment: .trailing)
                if costs {
                    Text(locale.text("Cost")).frame(width: 94, alignment: .trailing)
                    Text(locale.text("$/1M tok")).frame(width: 112, alignment: .trailing)
                }
                Color.clear.frame(width: 14, height: 1)
            }.font(.callout).foregroundStyle(TDColor.sub)
            ForEach(models, id: \.name) { model in
                Divider()
                Button {
                    store.inspection = .model(model)
                } label: {
                    HStack {
                        let color = TDColor.model(model.colorIndex)
                        Text((model.colorIndex + 1).formatted()).font(.body.monospaced().bold())
                            .foregroundStyle(color).frame(width: 30, height: 30)
                            .background(color.opacity(0.12), in: .rect(cornerRadius: 9))
                        VStack(alignment: .leading, spacing: 7) {
                            Text(L10n.modelDisplayName(model.name, locale: locale)).font(.headline)
                                .fixedSize(horizontal: false, vertical: true)
                            GaugeLine(fraction: model.fraction(byCost: byCost), color: color)
                        }
                        Text(TDFormat.percent(model.usage.cacheHitPercent))
                            .foregroundStyle(TDColor.jade).fixedSize()
                            .frame(width: 76, alignment: .trailing)
                        share(TDFormat.tokens(model.usage.totalTokens), model.tokenShare).frame(
                            width: 92, alignment: .trailing)
                        if costs {
                            share(locale.money(model.usage.cost), model.costShare).frame(
                                width: 94, alignment: .trailing)
                            Text(locale.money(model.dollarsPerMillion)).frame(width: 112, alignment: .trailing)
                        }
                        Image(systemName: "chevron.right").foregroundStyle(TDColor.sub).frame(width: 14)
                    }.contentShape(.rect)
                }.buttonStyle(.plain)
            }
        }
    }
    private func share(_ amount: String, _ fraction: Double?) -> some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text(amount).fontWeight(.medium)
            Text(fraction.map { TDFormat.percent($0 * 100) } ?? "—").font(.caption).foregroundStyle(TDColor.sub)
        }
    }
}
