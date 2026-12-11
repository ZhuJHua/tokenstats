import SwiftUI
import TokenDeckCore

struct CalendarHeatmapView: View {
    let heatmap: Heatmap, showBlocks: Bool
    @Environment(\.locale) private var locale
    private let calendar = DashboardProjector.calendar()
    private let shades = [0.0, 0.28, 0.50, 0.75, 1.0]
    private var displayingBlocks: Bool { showBlocks && !heatmap.blocks.isEmpty }
    private func cell(_ c: ActivityCell) -> some View {
        let date =
            TDFormat.fullDate(c.date, locale: locale)
            + (displayingBlocks ? " " + TDFormat.shortTime(c.date, locale: locale) : "")
        let detail =
            locale.format("%@ tokens", TDFormat.tokens(c.tokens))
            + (c.cost.map { " · " + TDFormat.currency($0, locale: locale) } ?? "")
        return RoundedRectangle(cornerRadius: 2).fill(TDColor.controlSurface).overlay {
            RoundedRectangle(cornerRadius: 2).fill(TDColor.tokenCacheRead.opacity(shades[c.intensity]))
        }.help(date + "\n" + detail).accessibilityLabel(date + ", " + detail)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Heading(
                "Activity heatmap", displayingBlocks ? "Recent billing block activity" : "Daily activity intensity"
            )
            Spacer(minLength: 0)
            if displayingBlocks {
                HStack(spacing: 3) { ForEach(heatmap.blocks, id: \.date) { cell($0) } }.frame(height: 16)
            } else {
                grid
            }
            Spacer(minLength: 0)
            HStack(spacing: 4) {
                Spacer()
                Text(locale.text("Less"))
                ForEach(shades, id: \.self) { shade in
                    RoundedRectangle(cornerRadius: 2).fill(TDColor.tokenCacheRead.opacity(max(0.12, shade))).frame(
                        width: 10, height: 10)
                }
                Text(locale.text("More"))
            }.font(.caption)
        }.dashboardCard()
    }
    private var grid: some View {
        let months = CalendarHeatmapBuilder.monthLabels(
            for: heatmap.weeks, calendar: calendar, locale: locale, minColumnSpacing: 3)
        let days = CalendarHeatmapBuilder.weekdayLabels(calendar: calendar, locale: locale)
        return GeometryReader { proxy in
            let count = CGFloat(max(1, heatmap.weeks.count))
            let pitch = max(1, (proxy.size.width - 40) / count)
            let size = min(16, max(1, pitch - 2))
            HStack(alignment: .bottom, spacing: 6) {
                VStack(spacing: 3) {
                    ForEach(days.indices, id: \.self) { index in
                        Text(days[index]).frame(width: 30, height: size, alignment: .trailing)
                    }
                }
                HStack(alignment: .bottom, spacing: 0) {
                    ForEach(heatmap.weeks.indices, id: \.self) { index in
                        VStack(alignment: .leading, spacing: 3) {
                            Color.clear.frame(height: 16).overlay(
                                alignment: index == heatmap.weeks.count - 1 ? .trailing : .leading
                            ) {
                                if let month = months[index] { Text(month).fixedSize() }
                            }
                            ForEach(heatmap.weeks[index], id: \.date) { cell($0).frame(width: size, height: size) }
                        }.frame(width: pitch, alignment: .leading)
                    }
                }
            }.font(.caption).foregroundStyle(.secondary)
        }.frame(height: 150)
    }
}
