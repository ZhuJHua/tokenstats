import Charts
import SwiftUI
import TokenDeckCore

struct ModelsView: View {
    let s: DashboardSnapshot
    @Bindable var store: AppStore
    @Environment(\.locale) private var locale
    private var costs: Bool { store.costs(s) }

    var body: some View {
        let byCost = store.ranksByCost(s)
        let distribution = s.modelDistribution(byCost: byCost)
        VStack(spacing: 16) {
            if !distribution.donut.isEmpty {
                HStack(spacing: 32) {
                    ModelDonut(slices: distribution.donut, modelCount: s.models.count, byCost: byCost) {
                        store.inspection = .model($0)
                    }
                    VStack(alignment: .leading, spacing: 11) {
                        HStack {
                            Heading(byCost ? "Cost by model" : "Tokens by model", "chart.pie")
                            Spacer()
                            if store.canRankByCost(s) {
                                Segments(
                                    options: [(false, "Cost"), (true, "Tokens")],
                                    selection: $store.rankModelsByTokens,
                                    title: "Chart mode")
                            }
                        }
                        ForEach(distribution.donut, id: \.name) { model in
                            Button {
                                store.inspection = .model(model)
                            } label: {
                                HStack {
                                    Circle().fill(TDColor.model(model.colorIndex)).frame(width: 10, height: 10)
                                    Text(L10n.modelDisplayName(model.name, locale: locale))
                                    Spacer()
                                    Text(TDFormat.percent(model.fraction(byCost: byCost) * 100)).bold()
                                }.contentShape(.rect)
                            }.buttonStyle(.plain)
                        }
                    }
                }.panel(24)
            }
            LazyVStack(alignment: .leading, spacing: 12) {
                Heading(byCost ? "Ranked by cost" : "Ranked by total tokens", "list.number")
                ModelRanking(models: distribution.ranked, costs: costs, byCost: byCost, store: store)
            }.panel()
        }
    }
}

extension ModelSummary {
    func fraction(byCost: Bool) -> Double { byCost ? costShare ?? 0 : tokenShare }
}

private struct ModelDonut: View {
    let slices: [ModelSummary]
    let modelCount: Int
    let byCost: Bool
    let inspect: (ModelSummary) -> Void
    @Environment(\.locale) private var locale
    @State private var angle: Double?

    private var hoveredModel: ModelSummary? {
        guard let angle else { return nil }
        var end = 0.0
        var last: ModelSummary?
        for model in slices where model.fraction(byCost: byCost) > 0 {
            end += model.fraction(byCost: byCost)
            if angle <= end { return model }
            last = model
        }
        // The final positive slice may end a few ulps short of one.
        return last
    }

    var body: some View {
        let hovered = hoveredModel
        Chart(slices, id: \.name) { model in
            SectorMark(
                angle: .value(locale.text("Share"), model.fraction(byCost: byCost)),
                innerRadius: .ratio(0.72), angularInset: 1.5
            )
            .cornerRadius(5).foregroundStyle(TDColor.model(model.colorIndex))
            .opacity(hovered == nil || hovered?.name == model.name ? 1 : 0.36)
            .accessibilityLabel(L10n.modelDisplayName(model.name, locale: locale))
        }
        .chartAngleSelection(value: $angle)
        .onHover { if !$0 { angle = nil } }
        .onTapGesture {
            if let hovered { inspect(hovered) }
        }
        .frame(width: 200, height: 200).overlay {
            VStack(spacing: 4) {
                if let hovered {
                    Text(L10n.modelDisplayName(hovered.name, locale: locale))
                        .font(.callout.bold()).multilineTextAlignment(.center)
                        .lineLimit(3).minimumScaleFactor(0.75)
                    Text(TDFormat.percent(hovered.fraction(byCost: byCost) * 100)).readout()
                    Text(
                        byCost
                            ? locale.money(hovered.usage.cost)
                            : locale.format("%@ tokens", TDFormat.tokens(hovered.usage.totalTokens))
                    )
                    .font(.caption).foregroundStyle(TDColor.sub)
                } else {
                    Text(modelCount.formatted()).readout()
                    Text(locale.text("Model count")).foregroundStyle(TDColor.sub)
                }
            }.frame(width: 112).allowsHitTesting(false)
        }
    }
}
