import SwiftUI
import TokenDeckCore

struct ActivityMap: View {
    let map: Heatmap
    let costs: Bool
    @Environment(\.locale) private var locale
    @State private var hoveredDate: Date?
    private var hovered: ActivityCell? {
        guard let hoveredDate else { return nil }
        return map.weeks.joined().first { $0.date == hoveredDate }
    }
    private func description(_ cell: ActivityCell) -> String {
        TDFormat.fullDate(cell.date, locale: locale) + "   "
            + locale.format("%@ tokens", TDFormat.tokens(cell.tokens))
            + (costs && cell.cost != nil ? "   " + locale.money(cell.cost) : "")
    }
    var body: some View {
        let cal = DashboardProjector.calendar()
        let months = CalendarHeatmapBuilder.monthLabels(for: map.weeks, calendar: cal, locale: locale)
        let weekdays = CalendarHeatmapBuilder.weekdayLabels(calendar: cal, locale: locale)
        VStack(alignment: .leading, spacing: 13) {
            HStack {
                Heading("Activity heatmap", "calendar")
                Spacer()
                Text(locale.text("Last 16 weeks")).foregroundStyle(TDColor.sub)
            }
            HStack(spacing: 5) {
                VStack(spacing: 5) {
                    Color.clear.frame(height: 16)
                    ForEach(weekdays.indices, id: \.self) { i in
                        Text(weekdays[i]).frame(height: 16)
                    }
                }.frame(width: 38)
                ForEach(map.weeks.indices, id: \.self) { i in
                    VStack(spacing: 5) {
                        Color.clear.frame(height: 16).overlay {
                            Text(months[i] ?? "").fixedSize()
                        }
                        ForEach(map.weeks[i], id: \.date) { cell in
                            RoundedRectangle(cornerRadius: 4)
                                .fill(
                                    cell.intensity == 0
                                        ? TDColor.track
                                        : TDColor.jade.opacity(0.14 + Double(cell.intensity) * 0.215)
                                )
                                .frame(height: 16)
                                .overlay {
                                    if cell.date == hoveredDate {
                                        RoundedRectangle(cornerRadius: 4).strokeBorder(TDColor.iris, lineWidth: 2)
                                            .allowsHitTesting(false)
                                    }
                                }
                                .onHover { inside in
                                    if inside {
                                        hoveredDate = cell.date
                                    } else if hoveredDate == cell.date {
                                        hoveredDate = nil
                                    }
                                }.onDisappear {
                                    if hoveredDate == cell.date { hoveredDate = nil }
                                }.accessibilityLabel(description(cell))
                        }
                    }
                }
            }
            HStack {
                Text(hovered.map(description) ?? locale.text("Daily activity intensity"))
                Spacer()
                Text(locale.text("Less"))
                ForEach(1...4, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 3).fill(TDColor.jade.opacity(0.14 + Double(i) * 0.215))
                        .frame(width: 13, height: 13)
                }
                Text(locale.text("More"))
            }
        }.font(.caption).foregroundStyle(TDColor.sub).panel()
    }
}
