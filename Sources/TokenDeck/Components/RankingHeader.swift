import SwiftUI
import TokenDeckCore

struct RankingHeader: View {
    let title: String
    @Bindable var store: AppStore
    let canRankByCost: Bool
    let showRefresh: Bool
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(spacing: 12) {
            Heading(title)
            if showRefresh {
                Button(action: store.refreshPricingCatalog) {
                    HStack(spacing: 5) {
                        Text(locale.text("Unpriced models · Refresh pricing"))
                        if store.refreshingPricing { ProgressView().controlSize(.mini) }
                    }
                }.buttonStyle(.plain).font(.system(size: 11.5)).foregroundStyle(TDColor.accent)
                    .disabled(store.refreshingPricing)
            }
            Spacer(minLength: 0)
            if canRankByCost {
                Segments(options: [(true, "By tokens"), (false, "By cost")],
                         selection: $store.rankModelsByTokens, title: "Rank by")
            }
        }
    }
}
