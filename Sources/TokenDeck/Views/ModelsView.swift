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

    var body: some View {
        VStack(spacing: 16) {
            if !s.donut.isEmpty {
                HStack(spacing: 32) {
                    Chart(s.donut, id: \.name) { model in
                        SectorMark(
                            angle: .value(locale.text("Share"), fraction(model)),
                            innerRadius: .ratio(0.72), angularInset: 1.5
                        )
                        .cornerRadius(5).foregroundStyle(TDColor.model(model.colorIndex))
                        .accessibilityLabel(L10n.modelDisplayName(model.name, locale: locale))
                    }
                    .chartAngleSelection(value: $angle)
                    .onChange(of: angle) {
                        guard let angle else { return }
                        var end = 0.0
                        for model in s.donut where fraction(model) > 0 {
                            end += fraction(model)
                            if angle <= end {
                                store.inspection = .model(model)
                                break
                            }
                        }
                        self.angle = nil
                    }
                    .frame(width: 200, height: 200).overlay {
                        VStack {
                            Text(s.models.count.formatted()).readout()
                            Text(locale.text("Model count")).foregroundStyle(TDColor.sub)
                        }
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
