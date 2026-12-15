import Charts
import SwiftUI
import TokenDeckCore

struct MenuBarPopoverView: View {
    @Bindable var store: AppStore
    @Environment(\.locale) private var locale
    @Environment(\.openWindow) private var open
    @Environment(\.openSettings) private var settings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Brand().frame(width: 32, height: 32)
                Text(verbatim: "TokenDeck").font(.headline)
                Spacer()
                if store.refreshing { ProgressView().controlSize(.small) }
                Button(locale.text("Refresh usage"), systemImage: "arrow.clockwise") { store.refresh(manual: true) }
                    .disabled(store.refreshing).help(locale.text("Refresh usage"))
                Button(locale.text("Settings"), systemImage: "gearshape") {
                    dismiss()
                    NSApp.activate(ignoringOtherApps: true)
                    settings()
                }.help(locale.text("Settings"))
            }.labelStyle(.iconOnly).buttonStyle(.borderless)
            Segments(
                options: [(TimeRange.today, "Today"), (.last7d, "7D"), (.last30d, "30D")],
                selection: $store.popRange, title: "Time range")
            if let warning = store.syncWarning {
                Label(locale.text(warning), systemImage: "exclamationmark.triangle")
                    .font(.callout).foregroundStyle(TDColor.ember)
            } else if let message = store.toast {
                Text(locale.text(message)).foregroundStyle(TDColor.jade)
            }
            if let s = store.popSnapshot {
                let costs = store.costs(s)
                if let agent = store.filter.agent {
                    Text(DashboardProjector.agentName(agent)).font(.caption)
                }
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(
                            costs
                                ? locale.money(s.totals.cost)
                                : locale.format("%@ tokens", TDFormat.tokens(s.totals.totalTokens))
                        ).readout()
                        Spacer()
                        if costs {
                            Text(locale.format("%@ tokens", TDFormat.tokens(s.totals.totalTokens))).font(.headline)
                        }
                    }
                    Text(locale.format("Cache hit %@", TDFormat.percent(s.totals.cacheHitPercent)))
                        .foregroundStyle(TDColor.jade)
                    Divider()
                    MenuWeekChart(week: s.popover, costs: costs)
                }.panel(14)
                VStack(alignment: .leading, spacing: 10) {
                    Heading("Top models", "square.stack.3d.up")
                    if s.popover.topModels.isEmpty { EmptyState() }
                    ForEach(s.popover.topModels.prefix(3), id: \.name) { model in
                        Button {
                            store.page = .models
                            store.filter.timeRange = store.popRange
                            store.inspection = .model(model)
                            dashboard()
                        } label: {
                            HStack {
                                Circle().fill(TDColor.model(model.colorIndex)).frame(width: 8, height: 8)
                                Text(L10n.modelDisplayName(model.name, locale: locale)).fixedSize(
                                    horizontal: false, vertical: true)
                                Spacer()
                                Text(
                                    costs
                                        ? locale.money(model.usage.cost) : TDFormat.tokens(model.usage.totalTokens)
                                ).bold().lineLimit(1).fixedSize().layoutPriority(1)
                            }.contentShape(.rect)
                        }.buttonStyle(.plain)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            } else if store.syncWarning == nil {
                ProgressView(locale.text("Reading local usage…"))
            }
            Divider()
            HStack {
                Button(locale.text("Open Dashboard ⌘D"), action: dashboard).buttonStyle(.borderedProminent).tint(
                    TDColor.action
                )
                .keyboardShortcut("d")
                Spacer()
                Button(locale.text("Quit")) { NSApp.terminate(nil) }.buttonStyle(.borderless)
            }
        }.padding(17).frame(width: 354).background(TDColor.canvas).tint(TDColor.iris).monospacedDigit()
    }
    private func dashboard() {
        dismiss()
        AppDelegate.dashboard(open)
    }
}

private struct MenuWeekChart: View {
    let week: PopoverSummary
    let costs: Bool
    @Environment(\.locale) private var locale
    @State private var weekday: String?

    private func amount(_ usage: UsageAmount) -> String {
        costs ? locale.money(usage.cost) : locale.format("%@ tokens", TDFormat.tokens(usage.totalTokens))
    }

    var body: some View {
        // Seven consecutive calendar days have unique localized weekday labels.
        let focus = week.dailyBars.first { TDFormat.shortWeekday($0.date, locale: locale) == weekday }
        HStack {
            Text(
                focus.map { TDFormat.fullDate($0.date, locale: locale) }
                    ?? locale.text(costs ? "Last 7 days spend" : "Last 7 days tokens")
            )
            .foregroundStyle(TDColor.sub)
            Spacer()
            Text(amount(focus?.usage ?? week.last7d)).fontWeight(.semibold).fixedSize()
        }.font(.caption)
        Chart(week.dailyBars, id: \.date) { day in
            BarMark(
                x: .value(locale.text("Date"), TDFormat.shortWeekday(day.date, locale: locale)),
                y: .value(
                    locale.text(costs ? "Cost" : "Tokens"),
                    costs ? day.usage.cost ?? 0 : Double(day.usage.totalTokens))
            )
            .cornerRadius(4)
            .foregroundStyle(day.date == week.dailyBars.last?.date ? TDColor.jade : TDColor.iris)
            .opacity(focus == nil || focus?.date == day.date ? 1 : 0.4)
        }
        .chartXSelection(value: $weekday)
        .chartYAxis(.hidden)
        .frame(height: 72)
        .onHover { if !$0 { weekday = nil } }
        .onDisappear { weekday = nil }
    }
}
