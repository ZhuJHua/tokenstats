import SwiftUI
import TokenDeckCore

struct ModelRanking: View {
    @Environment(\.locale) private var locale
    let models: [ModelSummary], costs: Bool, inspect: (ModelSummary) -> Void
    var body: some View {
        VStack(spacing: 0) {
            Divider()
            if models.isEmpty { EmptyState() }
            ForEach(Array(models.enumerated()), id: \.element.name) { index, model in
                let share = costs ? model.costShare : model.tokenShare
                Button {
                    inspect(model)
                } label: {
                    EditorialRow(columns: [.fixed(22), .flexible(1.25), .flexible(1), .fixed(80), .fixed(36)]) {
                        Text(String(format: "%02d", index + 1)).foregroundStyle(TDColor.axis).frame(width: 22)
                        Text(L10n.modelDisplayName(model.name, locale: locale)).font(.callout.monospaced()).lineLimit(2).frame(
                            maxWidth: .infinity, alignment: .leading)
                        Rail(fraction: share ?? 0, color: index == 0 ? TDColor.data : TDColor.mid, height: 3).frame(
                            maxWidth: .infinity)
                        Text(costs ? locale.money(model.usage.cost) : TDFormat.tokens(model.usage.totalTokens))
                            .frame(minWidth: 80, alignment: .trailing)
                        Text(percent(share.map { $0 * 100 })).foregroundStyle(TDColor.axis).frame(
                            minWidth: 36, alignment: .trailing)
                    }.font(.caption.monospaced()).padding(.vertical, 8).contentShape(.rect)
                }.buttonStyle(.plain)
                Divider()
            }
        }
    }
}
