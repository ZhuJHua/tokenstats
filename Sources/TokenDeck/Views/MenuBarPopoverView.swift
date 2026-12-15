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
            if let message = store.banner ?? store.toast {
                Text(locale.text(message)).foregroundStyle(store.banner == nil ? TDColor.jade : TDColor.ember)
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
                    Text(locale.text(costs ? "Last 7 days spend" : "Last 7 days tokens")).font(.caption)
                        .foregroundStyle(TDColor.sub)
                    Chart(s.popover.dailyBars, id: \.date) { day in
                        BarMark(
                            x: .value(locale.text("Date"), TDFormat.shortWeekday(day.date, locale: locale)),
                            y: .value(
                                locale.text(costs ? "Cost" : "Tokens"),
                                costs ? day.usage.cost ?? 0 : Double(day.usage.totalTokens))
                        )
                        .cornerRadius(4).foregroundStyle(
                            day.date == s.popover.dailyBars.last?.date ? TDColor.jade : TDColor.iris)
                    }.chartYAxis(.hidden).frame(height: 72)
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
                                ).bold()
                            }.contentShape(.rect)
                        }.buttonStyle(.plain)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            } else if store.banner == nil {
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
