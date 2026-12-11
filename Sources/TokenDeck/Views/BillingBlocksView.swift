import SwiftUI
import TokenDeckCore

struct BillingBlocksView: View {
    let s: DashboardSnapshot
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let b = s.activeBlock {
                BlockProgressCard(b: b, costs: s.costVisible)
            } else {
                EmptyState("No active 5-hour block.").card()
            }
            LazyVStack(alignment: .leading, spacing: 10) {
                Heading("Historical blocks & gaps", "Completed windows in the selected period")
                if s.historicalBlocks.isEmpty { EmptyState("No completed blocks in this period.") }
                ForEach(s.historicalBlocks, id: \.id) { b in
                    Divider()
                    if b.isGap {
                        Text("Gap · \(TDFormat.duration(minutes: b.durationMinutes)) inactive").numeric(10)
                            .padding(6).background(
                                TDColor.windowBackground, in: RoundedRectangle(cornerRadius: 4))
                    } else {
                        HStack {
                            VStack(alignment: .leading) {
                                Text("\(b.start.formatted(date: .abbreviated,time: .omitted)) · \(b.window)")
                                    .numeric(12, .medium)
                                Text(b.models.joined(separator: " · ")).font(.caption2).foregroundStyle(
                                    .secondary)
                            }.frame(maxWidth: .infinity, alignment: .leading)
                            VStack(alignment: .leading) {
                                Text("\(TDFormat.tokens(b.totalTokens)) tok · \(b.entries) entries").numeric()
                                Rail(
                                    fraction: (b.currentPercentOfLimit ?? 0) / 100,
                                    color: TDColor.tokenCacheRead)
                            }.frame(maxWidth: .infinity)
                            if s.costVisible { Text(money(b.cost)).numeric(12, .semibold) }
                        }
                    }
                }
            }.card()
        }
    }
}
