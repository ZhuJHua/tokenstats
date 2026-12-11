import Charts
import SwiftUI
import TokenDeckCore

struct ModelDonutChart: View {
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
        snapshot.costVisible ? money(usage.cost) : TDFormat.tokens(usage.totalTokens)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Heading(snapshot.costVisible ? "Model cost breakdown" : "Model usage breakdown", "Share by model")
            if snapshot.donut.isEmpty {
                EmptyState()
            } else {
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
            }
        }.card()
    }
    private var ring: some View {
        Chart(snapshot.donut, id: \.name) { m in
            SectorMark(
                angle: .value("Share", value(m)), innerRadius: .ratio(0.68),
                outerRadius: .ratio(current?.name == m.name ? 1 : 0.96), angularInset: 1.5
            ).foregroundStyle(TDColor.series(m.name))
        }.chartAngleSelection(value: $angle).chartBackground { _ in
            VStack {
                Text(display(current?.usage ?? snapshot.totals)).numeric(17, .semibold).minimumScaleFactor(
                    0.55)
                Text(current?.name ?? (snapshot.costVisible ? "Total cost" : "Total tokens")).font(
                    .system(size: 9)
                ).lineLimit(1)
            }.frame(width: 76)
        }.frame(width: 120, height: 120).accessibilityLabel(
            "Usage share across \(snapshot.models.count) models"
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
                        Circle().fill(TDColor.series(m.name)).frame(width: 6, height: 6)
                        Text(m.name).lineLimit(1).truncationMode(.middle)
                        Spacer()
                        Text(display(m.usage)).numeric(10)
                        Text(percent((snapshot.costVisible ? m.costShare : m.tokenShare).map { $0 * 100 }))
                            .numeric(9)
                    }
                }.font(.caption2).buttonStyle(.plain).onHover { hovered = $0 ? m.name : nil }.help(m.name)
            }
        }.frame(minWidth: 128)
    }
}
