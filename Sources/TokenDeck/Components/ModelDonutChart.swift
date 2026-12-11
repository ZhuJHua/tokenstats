import Charts
import SwiftUI
import TokenDeckCore

struct ModelDonutChart: View {
    @Environment(\.locale) private var locale
    let snapshot: DashboardSnapshot, inspect: (ModelSummary) -> Void
    @State private var angle: Double?
    @State private var hovered: String?
    private func value(_ m: ModelSummary) -> Double {
        snapshot.costVisible ? m.usage.cost ?? 0 : Double(m.usage.totalTokens)
    }
    private var current: ModelSummary? {
        if let hovered { return snapshot.donut.first { $0.name == hovered } }
        guard let angle else { return nil }
        var sum = 0.0
        return snapshot.donut.first {
            sum += value($0)
            return sum > angle
        }
    }
    private func display(_ usage: UsageAmount) -> String {
        snapshot.costVisible ? locale.money(usage.cost) : TDFormat.tokens(usage.totalTokens)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Heading(snapshot.costVisible ? "Model cost breakdown" : "Model usage breakdown", "Share by model")
            if snapshot.donut.isEmpty {
                EmptyState()
            } else {
                Spacer(minLength: 0)
                ViewThatFits(in: .horizontal) {
                    HStack {
                        ring
                        legend
                    }
                    VStack {
                        ring
                        legend
                    }
                }
                Spacer(minLength: 0)
            }
        }.dashboardCard()
    }
    private var ring: some View {
        Chart(snapshot.donut, id: \.name) { m in
            SectorMark(
                angle: .value(locale.text("Share"), value(m)), innerRadius: .ratio(0.66),
                outerRadius: .ratio(current?.name == m.name ? 1 : 0.94), angularInset: 1.5
            ).foregroundStyle(TDColor.modelColor(for: m))
        }.chartAngleSelection(value: $angle).chartBackground { _ in
            VStack {
                Text(display(current?.usage ?? snapshot.totals)).font(.headline.bold().monospacedDigit())
                    .lineLimit(1).minimumScaleFactor(0.55).allowsTightening(true)
                Text(
                    current.map { L10n.modelDisplayName($0.name, locale: locale) }
                        ?? locale.text(snapshot.costVisible ? "Total cost" : "Total tokens")
                )
                .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.tail)
            }.frame(maxWidth: 86)
        }.frame(width: 148, height: 148).accessibilityLabel(
            locale.format("Usage share across %d models", snapshot.models.count)
        ).onExitCommand {
            angle = nil
            hovered = nil
        }
    }
    private var legend: some View {
        VStack(spacing: 6) {
            ForEach(snapshot.donut, id: \.name) { m in
                Button {
                    inspect(m)
                } label: {
                    HStack(spacing: 4) {
                        Circle().fill(TDColor.modelColor(for: m)).frame(width: 8, height: 8)
                        Text(L10n.modelDisplayName(m.name, locale: locale)).lineLimit(1).truncationMode(.middle)
                        Spacer(minLength: 8)
                        Text(display(m.usage)).font(.footnote.monospacedDigit()).fixedSize()
                        Text(percent((snapshot.costVisible ? m.costShare : m.tokenShare).map { $0 * 100 }))
                            .font(.footnote.monospacedDigit()).frame(minWidth: 34, alignment: .trailing)
                    }
                }.font(.footnote).buttonStyle(.plain).onHover { hovered = $0 ? m.name : nil }.help(
                    L10n.modelDisplayName(m.name, locale: locale))
            }
        }.frame(minWidth: 128)
    }
}
