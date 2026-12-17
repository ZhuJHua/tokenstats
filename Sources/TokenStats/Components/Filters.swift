import SwiftUI
import TokenStatsCore

struct Filters: View {
    @Bindable var store: AppStore
    let snapshot: DashboardSnapshot
    @Environment(\.locale) private var locale
    @State private var showAgents = false
    @State private var custom = false
    @State private var start = Date.now
    @State private var end = Date.now

    var body: some View {
        Segments(
            options: [(TimeRange.today, "Today"), (.last7d, "7D"), (.last30d, "30D"), (.allTime, "All")],
            selection: $store.filter.timeRange, title: "Time range", compact: false)
        let active = store.presetRange == nil
        Button {
            start = snapshot.range.lowerBound
            end = snapshot.range.upperBound.addingTimeInterval(-1)
            custom = true
        } label: {
            HStack(spacing: 9) {
                ToolIcon.calendar.frame(width: 16, height: 16)
                if active { Text(TDFormat.dateRange(snapshot.range, locale: locale)) }
            }.toolPill(active: active, iconOnly: !active)
        }.buttonStyle(.plain).accessibilityLabel(locale.text("Custom date range"))
            .help(locale.text("Custom date range")).popover(isPresented: $custom) {
                VStack(alignment: .leading, spacing: 15) {
                    HStack {
                        Heading("Custom date range")
                        Spacer()
                        HStack(spacing: 6) {
                            Button(locale.text("Yesterday")) {
                                store.filter.timeRange = TimeRange.yesterday()
                                custom = false
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(TDColor.accent)
                            .interactivePointer()
                            Text(verbatim: "·")
                                .font(.system(size: 12))
                                .foregroundStyle(TDColor.tertiary)
                            Button(locale.text("This Month")) {
                                store.filter.timeRange = .thisMonth
                                custom = false
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(TDColor.accent)
                            .interactivePointer()
                        }.fixedSize()
                    }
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
                }.padding(20).frame(width: 304).tint(TDColor.accent)
            }
        let name = store.filter.agent.map(DashboardProjector.agentName) ?? locale.text("All Agents")
        Button {
            showAgents = true
        } label: {
            HStack(spacing: 9) {
                Text(name)
                ToolIcon.down.frame(width: 13, height: 13)
            }.toolPill(active: store.filter.agent != nil)
        }.buttonStyle(.plain).fixedSize()
            .accessibilityLabel(locale.text("Agent")).accessibilityValue(name)
            .popover(isPresented: $showAgents) {
                VStack(spacing: 0) {
                    option(nil, locale.text("All Agents"))
                    ForEach(snapshot.availableAgents, id: \.id) { agent in
                        option(agent.id, agent.displayName)
                    }
                    if let id = store.filter.agent, !snapshot.availableAgents.contains(where: { $0.id == id }) {
                        option(id, DashboardProjector.agentName(id))
                    }
                }.frame(minWidth: 154).padding(6)
            }
    }

    private func option(_ id: String?, _ name: String) -> some View {
        let selected = store.filter.agent == id
        return Button {
            store.filter.agent = id
            showAgents = false
        } label: {
            HStack {
                Text(name)
                Spacer()
                if selected { ToolIcon.check.frame(width: 14, height: 14).accessibilityHidden(true) }
            }.padding(.horizontal, 12).padding(.vertical, 7).rowHover()
                .foregroundStyle(selected ? TDColor.accent : TDColor.ink)
                .background(selected ? TDColor.tint : .clear, in: .rect(cornerRadius: 7))
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
    }
}
