import SwiftUI
import TokenDeckCore

struct BlockProgressCard: View {
    let b: BlockSummary, costs: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                LiveDot()
                Heading("Active 5-hour window")
                Spacer()
                StatusPill(block: b)
            }
            HStack {
                VStack(alignment: .leading) {
                    Text("Window time span").font(.caption)
                    Text(b.window).numeric(32, .semibold).tracking(-1.5).minimumScaleFactor(0.6)
                }
                Spacer()
                VStack(alignment: .trailing) {
                    Text("\(TDFormat.duration(minutes: b.remainingMinutes)) left")
                    Text("\(TDFormat.duration(minutes: b.elapsedMinutes)) elapsed").foregroundStyle(
                        .secondary)
                }.numeric()
            }
            GeometryReader { g in
                Rail(fraction: (b.currentPercentOfLimit ?? 0) / 100, color: b.color, height: 10).overlay(
                    alignment: .leading
                ) {
                    if let projected = b.projectedTokens, let limit = b.limit, limit > 0 {
                        Rectangle().fill(TDColor.primaryText).frame(width: 2, height: 18).offset(
                            x: g.size.width * min(0.99, Double(projected) / Double(limit))
                        ).help("Projected \(TDFormat.tokens(projected)) tokens")
                    }
                }
            }.frame(height: 10)
            HStack {
                Text("\(TDFormat.tokens(b.totalTokens)) / \(b.limit.map(TDFormat.tokens) ?? "—") tokens")
                Spacer()
                Text(percent(b.currentPercentOfLimit))
            }.numeric()
            Divider()
            HStack {
                if costs { stat("Spend rate", b.costPerHour.map { money($0) + "/hr" } ?? "—") }
                stat(
                    "Token burn rate", b.tokensPerMinute.map { TDFormat.tokens(Int($0)) + " tok/min" } ?? "—")
                stat(
                    "Projected end",
                    (b.projectedTokens.map(TDFormat.tokens) ?? "—")
                        + (costs ? b.projectedCost.map { " · " + money($0) } ?? "" : ""))
            }
        }.card()
    }
    private func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(value).numeric(13, .medium)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
