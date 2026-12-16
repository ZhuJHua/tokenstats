import SwiftUI
import TokenStatsCore

struct RankingHeader: View {
    let title: String
    @Bindable var store: AppStore
    let canRankByCost: Bool
    let showRefresh: Bool
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            controls
            if showRefresh, let error = store.pricingError {
                Text(error.summary(locale: locale))
                    .font(.system(size: 11.5)).foregroundStyle(TDColor.warning)
            }
        }
    }

    private var controls: some View {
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
