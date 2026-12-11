import SwiftUI
import TokenDeckCore

struct MenuBarPopoverView: View {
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
                    Text("TokenDeck").font(TDTypography.card)
                    Spacer()
                    Segments(
                        options: [(.today, "Today"), (.last7d, "7D"), (.last30d, "30D")],
                        selection: $store.popRange)
                    AgentPicker(store: store, compact: true)
                }
                Divider()
                if store.cli == .missing {
                    HStack {
                        Label("ccusage not found", systemImage: "exclamationmark.triangle")
                        Spacer()
                        Button("Setup…") { dashboard(store.snapshot == nil ? .overview : .settings) }
                    }.padding(8).background(TDColor.warningSoftFill)
                }
                if let s = store.popSnapshot {
                    hero(s)
                    Button {
                        dashboard(.blocks)
                    } label: {
                        VStack(alignment: .leading, spacing: 7) {
                            HStack {
                                Label("Active 5h block", systemImage: "clock").font(.headline)
                                Spacer()
                                if let b = s.activeBlock { StatusPill(block: b) }
                            }
                            if let b = s.activeBlock {
                                HStack {
                                    Text(percent(b.currentPercentOfLimit)).numeric(16, .semibold)
                                    Spacer()
                                    Text("\(TDFormat.duration(minutes: b.remainingMinutes)) left").numeric(10)
                                }
                                Rail(fraction: (b.currentPercentOfLimit ?? 0) / 100, color: b.color)
                                Text(burn(b, s.costVisible)).numeric(10)
                            } else {
                                Text("No active block").foregroundStyle(.secondary)
                            }
                        }.padding(11).background(
                            TDColor.activeBlockInset, in: RoundedRectangle(cornerRadius: 8)
                        ).overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(TDColor.hairlineBorder))
                    }.buttonStyle(.plain)
                    HStack {
                        Text("Last 7 days").font(.headline)
                        Spacer()
                        Text(
                            s.costVisible
                                ? money(s.popover.last7d.cost) : TDFormat.tokens(s.popover.last7d.totalTokens)
                        ).numeric()
                    }
                    TokenStackedChart(
                        buckets: s.popover.dailyBars, costVisible: s.costVisible, mini: true, height: 68)
                    HStack {
                        Text("Top models").font(.headline)
                        Spacer()
                        Text(s.costVisible ? "Cost share" : "Tokens").font(.caption).foregroundStyle(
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
                                    Circle().fill(TDColor.series(m.name)).frame(width: 7, height: 7)
                                    Text(m.name).font(.caption).lineLimit(1)
                                    Spacer()
                                    Text(
                                        s.costVisible
                                            ? money(m.usage.cost) : TDFormat.tokens(m.usage.totalTokens)
                                    ).numeric()
                                    Text(percent(100 * fraction)).numeric(10)
                                }
                                Rail(fraction: fraction, color: TDColor.series(m.name), height: 3)
                            }
                        }.buttonStyle(.plain)
                    }
                } else if store.refreshing {
                    ProgressView("Reading local usage…")
                } else if let banner = store.banner, store.cli != .missing {
                    Text(banner).font(.caption).textSelection(.enabled)
                }
            }.padding(.horizontal, 18).padding(.vertical, 17)
            Divider()
            HStack(spacing: 6) {
                let status = LivePill(store: store).state
                HStack(spacing: 2) {
                    LiveDot(color: status.1)
                    Text(status.0).numeric(9)
                }.help(status.0)
                Age(date: store.lastUpdated)
                RefreshButton(store: store).keyboardShortcut("r")
                Spacer(minLength: 0)
                Button("Open Dashboard ⌘D") { dashboard() }.keyboardShortcut("d")
                Button {
                    dashboard(.settings)
                } label: {
                    Image(systemName: "gearshape")
                }.keyboardShortcut(",").help("Settings")
                Divider().frame(height: 15)
                Button {
                    NSApp.terminate(nil)
                } label: {
                    Image(systemName: "power")
                }.keyboardShortcut("q").help("Quit TokenDeck")
            }.controlSize(.small).padding(.horizontal, 15).padding(.vertical, 10)
        }.frame(width: 364).background(TDColor.popoverSurface).background(.regularMaterial)
    }
    private func hero(_ s: DashboardSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(
                (store.popRange == .today ? "TODAY’S" : store.popRange == .last7d ? "7-DAY" : "30-DAY")
                    + (s.costVisible ? " COST" : " TOKENS")
            ).font(.system(size: 10, weight: .semibold)).tracking(0.9)
            Text(s.costVisible ? money(s.totals.cost) : TDFormat.tokens(s.totals.totalTokens)).numeric(
                36, .semibold
            ).tracking(-1.8)
            HStack {
                Label {
                    Text("\(TDFormat.tokens(s.totals.totalTokens)) tok")
                } icon: {
                    Image(systemName: "cube")
                }
                Label {
                    Text("\(TDFormat.percent(s.totals.cacheHitPercent)) cache")
                } icon: {
                    Image(systemName: "bolt.fill")
                }
            }.numeric(10).padding(4).background(TDColor.controlSurface, in: RoundedRectangle(cornerRadius: 5))
        }
    }
}
