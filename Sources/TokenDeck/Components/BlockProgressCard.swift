import SwiftUI
import TokenDeckCore

struct BlockProgressCard: View {
    @Environment(\.locale) private var locale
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
                    Text(locale.text("Window time span")).font(.caption)
                    Text(b.window(locale: locale)).font(.largeTitle.bold().monospacedDigit()).tracking(-1.5)
                        .minimumScaleFactor(0.6)
                }
                Spacer()
                VStack(alignment: .trailing) {
                    Text(locale.format("%@ left", TDFormat.duration(minutes: b.remainingMinutes, locale: locale)))
                    Text(locale.format("%@ elapsed", TDFormat.duration(minutes: b.elapsedMinutes, locale: locale)))
                        .foregroundStyle(
                            .secondary)
                }.font(.caption.monospacedDigit())
            }
            GeometryReader { g in
                Rail(fraction: (b.currentPercentOfLimit ?? 0) / 100, color: b.color, height: 10).overlay(
                    alignment: .leading
                ) {
                    if let projected = b.projectedTokens, let limit = b.limit, limit > 0 {
                        Rectangle().fill(TDColor.primaryText).frame(width: 2, height: 18).offset(
                            x: g.size.width * min(0.99, Double(projected) / Double(limit))
                        ).help(locale.format("Projected %@ tokens", TDFormat.tokens(projected)))
                    }
                }
            }.frame(height: 10)
            HStack {
                Text(
                    locale.format(
                        "%@ / %@ tokens", TDFormat.tokens(b.totalTokens), b.limit.map(TDFormat.tokens) ?? "—"))
                Spacer()
                Text(percent(b.currentPercentOfLimit))
            }.font(.caption.monospacedDigit())
            Divider()
            HStack {
                if costs {
                    stat("Spend rate", b.costPerHour.map { locale.format("%@/hr", locale.money($0)) } ?? "—")
                }
                stat(
                    "Token burn rate",
                    b.tokensPerMinute.map { locale.format("%@ tok/min", TDFormat.tokens(Int($0))) } ?? "—")
                stat(
                    "Projected end",
                    (b.projectedTokens.map(TDFormat.tokens) ?? "—")
                        + (costs ? b.projectedCost.map { " · " + locale.money($0) } ?? "" : ""))
            }
        }.dashboardCard()
    }
    private func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading) {
            Text(locale.text(label)).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.body.monospacedDigit())
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
