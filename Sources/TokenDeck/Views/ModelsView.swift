import Charts
import SwiftUI
import TokenDeckCore

struct ModelsView: View {
    let s: DashboardSnapshot
    let store: AppStore
    @Environment(\.locale) private var locale
    @State private var angle: Double?
    @State private var tokens = false
    private var costs: Bool { store.costs(s) }
    private var byCost: Bool { costs && !tokens && s.models.contains { ($0.costShare ?? 0) > 0 } }
    private func fraction(_ model: ModelSummary) -> Double { byCost ? model.costShare ?? 0 : model.tokenShare }

    private var hoveredModel: ModelSummary? {
        guard let angle else { return nil }
        var end = 0.0
        var last: ModelSummary?
        for model in s.donut where fraction(model) > 0 {
            end += fraction(model)
            if angle <= end { return model }
            last = model
        }
        // The final positive slice may end a few ulps short of one.
        return last
    }

    var body: some View {
        let hovered = hoveredModel
        VStack(spacing: 16) {
            if !s.donut.isEmpty {
                HStack(spacing: 32) {
                    Chart(s.donut, id: \.name) { model in
                        SectorMark(
                            angle: .value(locale.text("Share"), fraction(model)),
                            innerRadius: .ratio(0.72), angularInset: 1.5
                        )
                        .cornerRadius(5).foregroundStyle(TDColor.model(model.colorIndex))
                        .opacity(hovered == nil || hovered?.name == model.name ? 1 : 0.36)
                        .accessibilityLabel(L10n.modelDisplayName(model.name, locale: locale))
                    }
                    .chartAngleSelection(value: $angle)
                    .onHover { if !$0 { angle = nil } }
                    .onTapGesture {
                        if let hovered { store.inspection = .model(hovered) }
                    }
                    .frame(width: 200, height: 200).overlay {
                        VStack(spacing: 4) {
                            if let hovered {
                                Text(L10n.modelDisplayName(hovered.name, locale: locale))
                                    .font(.callout.bold()).multilineTextAlignment(.center)
                                    .lineLimit(3).minimumScaleFactor(0.75)
                                Text(TDFormat.percent(fraction(hovered) * 100)).readout()
                                Text(
                                    byCost
                                        ? locale.money(hovered.usage.cost)
                                        : locale.format("%@ tokens", TDFormat.tokens(hovered.usage.totalTokens))
                                )
                                .font(.caption).foregroundStyle(TDColor.sub)
                            } else {
                                Text(s.models.count.formatted()).readout()
                                Text(locale.text("Model count")).foregroundStyle(TDColor.sub)
                            }
                        }.frame(width: 112).allowsHitTesting(false)
                    }
                    VStack(alignment: .leading, spacing: 11) {
                        HStack {
                            Heading(byCost ? "Cost by model" : "Tokens by model", "chart.pie")
                            Spacer()
                            if costs && s.models.contains(where: { ($0.costShare ?? 0) > 0 }) {
                                Segments(
                                    options: [(false, "Cost"), (true, "Tokens")], selection: $tokens,
                                    title: "Chart mode")
                            }
                        }
                        ForEach(s.donut, id: \.name) { model in
                            Button {
                                store.inspection = .model(model)
                            } label: {
                                HStack {
                                    Circle().fill(TDColor.model(model.colorIndex)).frame(width: 10, height: 10)
                                    Text(L10n.modelDisplayName(model.name, locale: locale))
                                    Spacer()
                                    Text(TDFormat.percent(fraction(model) * 100)).bold()
                                }.contentShape(.rect)
                            }.buttonStyle(.plain)
                        }
                    }
                }.panel(24)
            }
            LazyVStack(alignment: .leading, spacing: 12) {
                Heading(costs ? "Ranked by cost" : "Ranked by total tokens", "list.number")
                ModelRanking(models: s.models, costs: costs, store: store)
            }.panel()
        }
    }
}
