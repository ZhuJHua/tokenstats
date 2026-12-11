import SwiftUI
import TokenDeckCore

struct CalendarHeatmapView: View {
    let heatmap: Heatmap, showBlocks: Bool
    private var displayingBlocks: Bool { showBlocks && !heatmap.blocks.isEmpty }
    private let weekdays = ["Mo", "", "We", "", "Fr", "", ""]
    private let shades = [0.0, 0.28, 0.50, 0.75, 1.0]
    private func cell(_ c: ActivityCell) -> some View {
        RoundedRectangle(cornerRadius: 2).fill(TDColor.controlSurface).overlay(
            RoundedRectangle(cornerRadius: 2).fill(
                TDColor.tokenCacheRead.opacity(shades[min(shades.count - 1, max(0, c.intensity))]))
        ).frame(width: displayingBlocks ? nil : 10, height: 10).help(
            "\(c.date.formatted(date: .abbreviated,time: displayingBlocks ? .shortened : .omitted))\n\(TDFormat.tokens(c.tokens)) tokens\(c.cost.map { " · " + money($0) } ?? "")"
        )
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Heading(
                    "Activity heatmap",
                    displayingBlocks
                        ? "Recent billing block activity" : "Daily activity intensity")
                Spacer()
                Image(systemName: "waveform.path.ecg")
            }
            if displayingBlocks {
                HStack(spacing: 3) { ForEach(heatmap.blocks, id: \.date) { cell($0) } }
            } else {
                HStack(alignment: .bottom, spacing: 3) {
                    VStack(spacing: 3) {
                        ForEach(weekdays.indices, id: \.self) { n in
                            Text(weekdays[n]).numeric(8).frame(height: 10)
                        }
                    }
                    ForEach(heatmap.weeks.indices, id: \.self) { i in
                        VStack(spacing: 3) {
                            Text(heatmap.monthLabels[i] ?? " ").numeric(8).fixedSize().frame(width: 8)
                            ForEach(heatmap.weeks[i], id: \.date) { cell($0) }
                        }
                    }
                }
            }
            HStack(spacing: 3) {
                Spacer()
                Text("Less")
                ForEach(shades, id: \.self) { s in
                    RoundedRectangle(cornerRadius: 2).fill(TDColor.tokenCacheRead.opacity(max(0.12, s)))
                        .frame(width: 9, height: 9)
                }
                Text("More")
            }.font(.caption2)
        }.accessibilityLabel("Activity heatmap, \(heatmap.weeks.count) weeks").card()
    }
}
