import SwiftUI
import TokenDeckCore

extension ModelSummary {
    func fraction(byCost: Bool) -> Double { byCost ? costShare ?? 0 : tokenShare }

    func costLabel(locale: Locale, perMillion: Bool = false) -> String {
        provenance == .unpriced ? locale.text("Unpriced") : locale.money(perMillion ? dollarsPerMillion : usage.cost)
    }
}

struct ModelMetrics: View {
    let model: ModelSummary
    let costs: Bool
    let byCost: Bool
    var compact = false
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(spacing: 0) {
            Text(TDFormat.tokens(model.usage.totalTokens))
                .fontWeight(byCost ? .regular : .semibold)
                .foregroundStyle(byCost ? TDColor.secondary : TDColor.ink)
                .frame(width: compact ? nil : 86, alignment: .trailing)
            if costs {
                let active = byCost && model.provenance != .unpriced
                if compact { Text(verbatim: " · ").foregroundStyle(TDColor.secondary) }
                Text(model.costLabel(locale: locale))
                    .fontWeight(active ? .semibold : .regular)
                    .foregroundStyle(active ? TDColor.ink : TDColor.secondary)
                    .frame(width: compact ? nil : 106, alignment: .trailing)
            }
        }.lineLimit(1).minimumScaleFactor(0.8)
    }
}
