import SwiftUI
import TokenDeckCore

extension TimeRange {
    var label: String {
        switch self {
        case .today: "Today"
        case .last7d: "7D"
        case .last30d: "30D"
        case .thisMonth: "This Month"
        case .allTime: "All Time"
        case .custom: "Custom…"
        }
    }
}

struct Filters: View {
    @Bindable var store: AppStore
    let snapshot: DashboardSnapshot
    @Environment(\.locale) private var locale
    @State private var custom = false
    @State private var start = Date.now
    @State private var end = Date.now

    var body: some View {
        Picker(locale.text("Agent"), selection: $store.filter.agent) {
            Text(locale.text("All Agents")).tag(String?.none)
            ForEach(snapshot.availableAgents, id: \.id) { agent in
                Text(agent.displayName).tag(Optional(agent.id))
            }
            if let id = store.filter.agent, !snapshot.availableAgents.contains(where: { $0.id == id }) {
                Text(DashboardProjector.agentName(id)).tag(Optional(id))
            }
        }.labelsHidden().fixedSize()
        Menu {
            ForEach([TimeRange.today, .last7d, .last30d, .thisMonth, .allTime], id: \.self) { range in
                Button {
                    store.filter.timeRange = range
                } label: {
                    if range == store.filter.timeRange {
                        Label(locale.text(range.label), systemImage: "checkmark")
                    } else {
                        Text(locale.text(range.label))
                    }
                }
            }
            Divider()
            Button(locale.text("Custom…")) {
                start = snapshot.range.lowerBound
                end = snapshot.range.upperBound.addingTimeInterval(-1)
                custom = true
            }
        } label: {
            Label(locale.text(store.filter.timeRange.label), systemImage: "calendar")
        }.fixedSize().popover(isPresented: $custom) {
            VStack(alignment: .leading, spacing: 15) {
                Heading("Custom date range", "calendar")
                DatePicker(locale.text("Start date"), selection: $start, displayedComponents: .date)
                DatePicker(locale.text("End date"), selection: $end, displayedComponents: .date)
                HStack {
                    Button(locale.text("Cancel")) { custom = false }.keyboardShortcut(.cancelAction)
                    Spacer()
                    Button(locale.text("Apply range")) {
                        let cal = DashboardProjector.calendar()
                        if let next = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: end)) {
                            store.filter.timeRange = .custom(start: cal.startOfDay(for: start), end: next)
                            custom = false
                        }
                    }.keyboardShortcut(.defaultAction).disabled(
                        Calendar.current.compare(start, to: end, toGranularity: .day) == .orderedDescending)
                }
            }.padding(20).frame(width: 304)
        }
    }
}
