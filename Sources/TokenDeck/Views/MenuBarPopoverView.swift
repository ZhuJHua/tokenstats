import SwiftUI
import TokenDeckCore

struct MenuBarPopoverView: View {
    @Environment(\.locale) private var locale
    @Bindable var store: AppStore
    @Environment(\.openWindow) var open
    @Environment(\.dismiss) var dismiss
    private func dashboard(_ page: SectionPage? = nil, model: ModelSummary? = nil) {
        if let page { store.page = page }
        if let model {
            store.filter.timeRange = store.popRange
            store.inspection = .model(model)
        }
        dismiss()
        AppDelegate.dashboard(open)
    }
    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    TokenDeckMark().fill(TDColor.brandAccent).frame(width: 22, height: 22)
                    Text("TokenDeck").font(.headline)
                    Spacer()
                    Segments(
                        options: [(.today, "Today"), (.last7d, "7D"), (.last30d, "30D")],
                        selection: $store.popRange, title: "Time range")
                    AgentPicker(store: store, compact: true)
                }
                Divider()
                if store.cli == .missing {
                    ContentUnavailableView {
                        Label(locale.text("ccusage not found"), systemImage: "terminal")
                    } actions: {
                        Button(locale.text("Setup…")) { dashboard(store.snapshot == nil ? .overview : .settings) }
                    }
                }
                if let s = store.popSnapshot {
                    hero(s)
                    Button {
                        dashboard(.blocks)
                    } label: {
                        VStack(alignment: .leading, spacing: 7) {
                            HStack {
                                Label(locale.text("Active 5h block"), systemImage: "clock").font(.headline)
                                Spacer()
                                if let b = s.activeBlock { StatusPill(block: b) }
                            }
                            if let b = s.activeBlock {
                                HStack {
                                    Text(percent(b.currentPercentOfLimit)).font(.headline.monospacedDigit())
                                    Spacer()
                                    Text(
                                        locale.format(
                                            "%@ left",
                                            TDFormat.duration(minutes: b.remainingMinutes, locale: locale))
                                    ).font(.caption.monospacedDigit())
                                }
                                Rail(fraction: (b.currentPercentOfLimit ?? 0) / 100, color: b.color)
                                Text(burn(b, s.costVisible, locale: locale)).font(.caption.monospacedDigit())
                            } else {
                                Text(locale.text("No active block")).foregroundStyle(.secondary)
                            }
                        }.padding(11).background(
                            TDColor.activeBlockInset, in: RoundedRectangle(cornerRadius: 8)
                        ).overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(TDColor.hairlineBorder))
                    }.buttonStyle(.plain)
                    HStack {
                        Text(locale.text("Last 7 days")).font(.headline)
                        Spacer()
                        Text(
                            s.costVisible
                                ? locale.money(s.popover.last7d.cost)
                                : TDFormat.tokens(s.popover.last7d.totalTokens)
                        ).font(.caption.monospacedDigit())
                    }
                    TokenStackedChart(
                        buckets: s.popover.dailyBars, costVisible: s.costVisible, mini: true, height: 68)
                    HStack {
                        Text(locale.text("Top models")).font(.headline)
                        Spacer()
                        Text(locale.text(s.costVisible ? "Cost share" : "Tokens")).font(.caption).foregroundStyle(
                            .secondary)
                    }
                    if s.popover.topModels.isEmpty { EmptyState() }
                    ForEach(s.popover.topModels, id: \.name) { m in
                        let fraction = (s.costVisible ? m.costShare : m.tokenShare) ?? 0
                        Button {
                            dashboard(.models, model: m)
                        } label: {
                            VStack(spacing: 5) {
                                HStack {
                                    Circle().fill(TDColor.modelColor(for: m)).frame(width: 7, height: 7)
                                    Text(L10n.modelDisplayName(m.name, locale: locale)).font(.caption).lineLimit(1)
                                    Spacer()
                                    Text(
                                        s.costVisible
                                            ? locale.money(m.usage.cost) : TDFormat.tokens(m.usage.totalTokens)
                                    ).font(.caption.monospacedDigit())
                                    Text(percent(100 * fraction)).font(.caption.monospacedDigit())
                                }
                                Rail(fraction: fraction, color: TDColor.modelColor(for: m), height: 3)
                            }
                        }.buttonStyle(.plain)
                    }
                } else if store.refreshing {
                    ProgressView(locale.text("Reading local usage…"))
                } else if let banner = store.banner, store.cli != .missing {
                    ContentUnavailableView {
                        Label(locale.text(banner), systemImage: "exclamationmark.triangle")
                    } actions: {
                        Button(locale.text("Retry connection")) { store.retry() }
                    }
                }
            }.padding(.horizontal, 18).padding(.vertical, 17)
            Divider()
            HStack(spacing: 6) {
                LivePill(store: store)
                Age(date: store.lastUpdated)
                RefreshButton(store: store).keyboardShortcut("r")
                Spacer(minLength: 0)
                Button(locale.text("Open Dashboard ⌘D")) { dashboard() }.keyboardShortcut("d")
                Button {
                    dashboard(.settings)
                } label: {
                    Label(locale.text("Settings"), systemImage: "gearshape").labelStyle(.iconOnly)
                }.keyboardShortcut(",").help(locale.text("Settings"))
                Divider().frame(height: 15)
                Button {
                    NSApp.terminate(nil)
                } label: {
                    Label(locale.text("Quit TokenDeck"), systemImage: "power").labelStyle(.iconOnly)
                }.keyboardShortcut("q").help(locale.text("Quit TokenDeck"))
            }.controlSize(.small).padding(.horizontal, 15).padding(.vertical, 10)
        }.frame(width: 400).background(TDColor.popoverSurface).background(.regularMaterial)
    }
    private func hero(_ s: DashboardSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(
                locale.format(
                    s.costVisible ? "%@ cost" : "%@ tokens",
                    locale.text(
                        store.popRange == .today
                            ? "Today" : store.popRange == .last7d ? "Last 7 days" : "Last 30 days"))
            ).font(.caption.bold()).tracking(0.9)
            Text(s.costVisible ? locale.money(s.totals.cost) : TDFormat.tokens(s.totals.totalTokens)).font(
                .largeTitle.bold().monospacedDigit()
            ).tracking(-1.8)
            HStack {
                Label {
                    Text(locale.format("%@ tokens", TDFormat.tokens(s.totals.totalTokens)))
                } icon: {
                    Image(systemName: "cube")
                }
                Label {
                    Text(locale.format("%@ cache hits", TDFormat.percent(s.totals.cacheHitPercent)))
                } icon: {
                    Image(systemName: "bolt.fill")
                }
            }.font(.caption.monospacedDigit()).padding(4).background(
                TDColor.controlSurface, in: RoundedRectangle(cornerRadius: 5))
        }
    }
}
