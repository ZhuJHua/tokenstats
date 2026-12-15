import SwiftUI
import TokenDeckCore

extension ModelSummary {
    fileprivate var cost: Double { usage.cost ?? 0 }
    fileprivate var spendShare: Double { costShare ?? 0 }
}

struct ModelsView: View {
    let s: DashboardSnapshot
    @Bindable var store: AppStore
    @Environment(\.locale) private var locale
    @State private var order = KeyPathComparator(\ModelSummary.usage.totalTokens, order: .reverse)
    private var costs: Bool { store.costs(s) }

    var body: some View {
        let byCost = store.ranksByCost(s)
        let models = s.modelDistribution(byCost: byCost).ranked
        VStack(spacing: 24) {
            VStack(spacing: 12) {
                RankingHeader(title: "Model distribution", store: store, canRankByCost: store.canRankByCost(s),
                              showRefresh: costs && models.contains { $0.provenance == .unpriced })
                if models.isEmpty {
                    EmptyState()
                } else {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(Array(models.enumerated()), id: \.element.name) { i, model in
                                bar(model, i, byCost, models.first?.fraction(byCost: byCost) ?? 0)
                            }
                        }
                    }.scrollIndicators(.never).frame(height: CGFloat(min(7, models.count)) * 29)
                }
            }.panel()
            VStack(spacing: 10) {
                Heading("Model details", range: s.range, trailing: true)
                Ledger(rows: ledgerRows(models), id: \.name, columns: columns(byCost), order: $order) {
                    store.inspection = .model($0)
                }
            }.panel()
        }.padding(.bottom, 32)
            .onChange(of: byCost, initial: true) {
                order =
                    byCost
                    ? KeyPathComparator(\ModelSummary.cost, order: .reverse)
                    : KeyPathComparator(\ModelSummary.usage.totalTokens, order: .reverse)
            }
            .onChange(of: costs) {
                if !costs && order.keyPath == \ModelSummary.cost {
                    order = KeyPathComparator(\ModelSummary.usage.totalTokens, order: .reverse)
                }
            }
    }

    private func ledgerRows(_ models: [ModelSummary]) -> [ModelSummary] {
        let costOrder = order.keyPath == \ModelSummary.cost
        guard costOrder || order.keyPath == \ModelSummary.usage.totalTokens else {
            return models.sorted(using: order)
        }
        return models.sorted { lhs, rhs in
            if costOrder && (lhs.provenance == .unpriced) != (rhs.provenance == .unpriced) {
                return rhs.provenance == .unpriced
            }
            if order.order == .forward {
                let comparison = order.compare(lhs, rhs)
                if comparison != .orderedSame { return comparison == .orderedAscending }
            }
            return lhs.ranksBefore(rhs, byCost: costOrder)
        }
    }

    private func bar(_ model: ModelSummary, _ index: Int, _ byCost: Bool, _ maximum: Double) -> some View {
        Button {
            store.inspection = .model(model)
        } label: {
            HStack(spacing: 0) {
                Text(L10n.modelDisplayName(model.name, locale: locale)).minimumScaleFactor(0.8).padding(.trailing, 8).frame(
                    width: 193, alignment: .leading)
                GaugeLine(
                    fraction: maximum > 0 ? model.fraction(byCost: byCost) / maximum : 0,
                    color: TDColor.modelRamp(index), height: 9)
                ModelMetrics(model: model, costs: costs, byCost: byCost)
            }.frame(height: 29).lineLimit(1).rowHover()
        }.buttonStyle(.plain).help(model.name)
    }

    private func columns(_ byCost: Bool) -> [LedgerColumn<ModelSummary>] {
        var columns: [LedgerColumn<ModelSummary>] = [
            .init("Model", 222, \.name) { L10n.modelDisplayName($0.name, locale: $1) },
            .init("Share", 85, byCost ? \.spendShare : \.tokenShare) { row, _ in
                TDFormat.percent(row.fraction(byCost: byCost) * 100)
            },
            .init("Cache hit", 105, \.usage.cacheHitPercent) { row, _ in
                TDFormat.percent(row.usage.cacheHitPercent)
            },
            .init("Input / Output", 155, \.usage.direct) { row, _ in row.usage.ioLabel },
            .init("Tokens", 105, \.usage.totalTokens) { row, _ in TDFormat.tokens(row.usage.totalTokens) },
        ]
        if costs {
            columns.append(.init("Cost", 120, \.cost, muted: { $0.provenance == .unpriced }) {
                $0.costLabel(locale: $1)
            })
        }
        return columns
    }
}
