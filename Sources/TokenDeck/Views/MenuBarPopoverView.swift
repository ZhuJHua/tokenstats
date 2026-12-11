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
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 6) {
                TokenDeckMark().fill(TDColor.ink).frame(width: 18, height: 18)
                Text(verbatim: "TokenDeck").font(.headline)
                Spacer()
                Segments(
                    options: [(.today, "Today"), (.last7d, "7D"), (.last30d, "30D")], selection: $store.popRange,
                    title: "Time range")
            }
            if store.cli == .missing {
                Text(locale.text("ccusage not found"))
                Button(locale.text("Setup…")) { dashboard(store.snapshot == nil ? .overview : .settings) }
            }
            if let s = store.popSnapshot {
                VStack(alignment: .leading, spacing: 4) {
                    Text(s.costVisible ? locale.money(s.totals.cost) : TDFormat.tokens(s.totals.totalTokens))
                        .font(.system(size: heroSize, weight: .medium, design: .monospaced)).tracking(-2)
                    Text(
                        locale.format("%@ tokens", TDFormat.tokens(s.totals.totalTokens)) + " · "
                            + locale.format("Cache hit %@", TDFormat.percent(s.totals.cacheHitPercent))
                    )
                    .foregroundStyle(TDColor.sub)
                }
                Divider()
                Button {
                    dashboard(.blocks)
                } label: {
                    VStack(spacing: 8) {
                        HStack {
                            Text(locale.text("5-hour window")).font(.headline)
                            Spacer()
                            if let b = s.activeBlock {
                                Text(
                                    percent(b.currentPercentOfLimit) + " · "
                                        + locale.format(
                                            "%@ left",
                                            TDFormat.duration(minutes: b.remainingMinutes, locale: locale)))
                            } else {
                                Text(locale.text("No active block"))
                            }
                        }
                        Rail(fraction: (s.activeBlock?.currentPercentOfLimit ?? 0) / 100, color: TDColor.data)
                    }.contentShape(.rect)
                }.buttonStyle(.plain)
                Divider()
                HStack {
                    Text(locale.text(s.costVisible ? "Last 7 days spend" : "Last 7 days")).font(.headline)
                    Spacer()
                    Text(
                        s.costVisible
                            ? locale.money(s.popover.last7d.cost) : TDFormat.tokens(s.popover.last7d.totalTokens))
                }
                UsageChart(buckets: s.popover.dailyBars, mode: .cost, costs: s.costVisible, mini: true)
                Divider()
                Text(locale.text("Top 3 models")).font(.headline)
                if s.popover.topModels.isEmpty { Text(locale.text("No usage in this period.")) }
                ForEach(s.popover.topModels.prefix(3), id: \.name) { m in
                    Button {
                        dashboard(.models, model: m)
                    } label: {
                        HStack {
                            Text(L10n.modelDisplayName(m.name, locale: locale)).lineLimit(1)
                            Spacer()
                            Text(s.costVisible ? locale.money(m.usage.cost) : TDFormat.tokens(m.usage.totalTokens))
                        }.font(.caption.monospaced()).contentShape(.rect)
                    }.buttonStyle(.plain)
                }
            } else if store.refreshing {
                ProgressView(locale.text("Reading local usage…"))
            }
            if let banner = store.banner, store.cli != .missing, store.popSnapshot != nil || !store.refreshing {
                // Shown alongside retained figures too, so stale numbers never hide a failed refresh.
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Circle().fill(TDColor.statusExceeds).frame(width: 5, height: 5).accessibilityHidden(true)
                    Text(locale.text(banner)).foregroundStyle(TDColor.sub).lineLimit(2)
                    Spacer()
                    Button(locale.text("Retry connection")) { store.retry() }.buttonStyle(.plain)
                }
            }
            Divider()
            HStack(spacing: 12) {
                Button(locale.text("Open window"), systemImage: "macwindow") { dashboard() }.keyboardShortcut("d")
                Spacer()
                RefreshButton(store: store).disabled(store.refreshing)
                Button(locale.text("Settings")) { dashboard(.settings) }.keyboardShortcut(",")
                Button(locale.text("Quit")) { NSApp.terminate(nil) }.keyboardShortcut("q")
            }.buttonStyle(.plain)
        }.font(.caption.monospacedDigit()).foregroundStyle(TDColor.ink).padding(20).frame(width: 320)
            .background { if #unavailable(macOS 26) { Rectangle().fill(.regularMaterial) } }
    }
    @ScaledMetric(relativeTo: .largeTitle) private var heroSize: CGFloat = 40
}
