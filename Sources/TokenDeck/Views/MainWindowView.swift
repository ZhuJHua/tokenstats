import SwiftUI
import TokenDeckCore

struct MainWindowView: View {
    @Bindable var store: AppStore
    @Environment(\.accessibilityReduceMotion) var reduced
    @State private var custom = false
    private let ranges: [(TimeRange?, String)] = [
        (.today, "Today"), (.last7d, "7D"), (.last30d, "30D"), (.thisMonth, "Month"), (.allTime, "All"),
        (nil, "Custom"),
    ]
    var body: some View {
        NavigationSplitView {
            sidebar.navigationSplitViewColumnWidth(min: 178, ideal: 212, max: 240)
        } detail: {
            ZStack(alignment: .trailing) {
                VStack(alignment: .leading, spacing: 12) {
                    header
                    if let banner = store.banner {
                        HStack {
                            Image(systemName: "exclamationmark.triangle")
                            Text(banner).font(.caption).lineLimit(3).help(banner)
                            Spacer()
                            Button("Dismiss") { store.banner = nil }
                        }.padding(8).background(
                            TDColor.warningSoftFill, in: RoundedRectangle(cornerRadius: 6))
                    }
                    content
                }.padding(18).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                if let item = store.inspection {
                    InspectorView(
                        item: item,
                        costs: store.filter.costMode != .hide && store.snapshot?.costVisible == true
                    ) { store.inspection = nil }.transition(
                        reduced ? .identity : .offset(x: 12, y: 0).combined(with: .opacity))
                }
            }.animation(TDMotion.standard(reduced), value: store.inspection != nil).background(
                TDColor.windowBackground
            ).overlay(alignment: .bottom) {
                if let text = store.toast {
                    Text(text).font(.caption).padding(10).background(
                        .regularMaterial, in: RoundedRectangle(cornerRadius: 7)
                    ).padding()
                }
            }.toolbar { toolbar }.toolbarBackground(TDColor.toolbarBackground, for: .windowToolbar)
        }.navigationTitle("").foregroundStyle(TDColor.primaryText).sheet(isPresented: $custom) {
            CustomRangeSheet(current: store.filter.timeRange) { store.filter.timeRange = $0 }
        }.frame(minWidth: 900, minHeight: 640)
    }
    @ViewBuilder private var content: some View {
        if store.page == .settings {
            ScrollView { SettingsView(store: store) }
        } else if store.snapshot == nil, store.cli == .missing {
            CLIOnboardingView(store: store).frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let s = store.snapshot {
            if store.page == .sessions {
                SessionsView(s: s, store: store)
            } else {
                ScrollView {
                    switch store.page {
                    case .overview: OverviewView(s: s, store: store)
                    case .models: ModelsView(s: s, store: store)
                    case .trends: TrendsView(s: s, store: store)
                    case .blocks: BillingBlocksView(s: s)
                    default: EmptyView()
                    }
                }.id(store.page)
            }
        } else if store.refreshing || store.banner == nil {
            ProgressView("Reading local usage…").frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            Button("Retry connection") { store.retry() }
        }
    }
    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(store.page.rawValue).font(TDTypography.title).tracking(-0.8)
                if store.page == .settings {
                    Text("Local preferences and system integration").font(.caption).foregroundStyle(
                        .secondary)
                } else {
                    Label(
                        (store.snapshot?.rangeLabel ?? "—") + " · "
                            + (store.filter.agent.map(DashboardProjector.agentName) ?? "All agents"),
                        systemImage: "calendar"
                    ).numeric().foregroundStyle(.secondary)
                }
            }
            Spacer()
            if store.page != .settings { LivePill(store: store) }
        }
    }
    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                TokenDeckMark().fill(TDColor.brandAccent).frame(width: 30, height: 30).shadow(
                    color: TDColor.tokenCacheRead.opacity(0.08), radius: 4, y: 1)
                Text("TokenDeck").font(.system(size: 20, weight: .semibold)).tracking(-0.7)
            }.padding(.bottom, 21)
            caps("Workspace")
            ForEach(SectionPage.allCases.filter { $0 != .settings }, id: \.self) { nav($0) }
            Divider().padding(.vertical, 12)
            caps("System")
            nav(.settings)
            Spacer()
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    LivePill(store: store)
                    Spacer()
                    Age(date: store.lastUpdated)
                }
                Label(store.engine, systemImage: "terminal")
                let agents = store.snapshot?.availableAgents ?? []
                Label(
                    agents.count > 2
                        ? "\(agents.count) agents"
                        : agents.isEmpty
                            ? "No agents detected" : agents.map(\.displayName).joined(separator: " · "),
                    systemImage: "cpu")
            }.font(.caption).lineLimit(1).card(10)
        }.padding(.horizontal, 12).padding(.top, 17).padding(.bottom, 12).background(
            TDColor.sidebarBackground
        ).background(.ultraThinMaterial)
    }
    private func caps(_ title: String) -> some View {
        Text(title.uppercased()).font(.system(size: 9, weight: .semibold)).tracking(0.9).foregroundStyle(
            TDColor.secondaryText
        ).padding(.leading, 8)
    }
    private func nav(_ page: SectionPage) -> some View {
        Button {
            store.page = page
        } label: {
            HStack(spacing: 10) {
                Image(systemName: page.symbol).foregroundStyle(
                    page == store.page ? TDColor.brandAccent : TDColor.secondaryText
                ).frame(width: 15)
                Text(page.rawValue).font(.system(size: 12, weight: page == store.page ? .medium : .regular))
                Spacer(minLength: 0)
                if page == .blocks, let block = store.snapshot?.activeBlock {
                    Tag(percent(block.currentPercentOfLimit), block.color, block.color.opacity(0.1))
                }
            }.padding(.horizontal, 8).frame(minHeight: 34).background(
                page == store.page ? TDColor.activeSurface : .clear, in: RoundedRectangle(cornerRadius: 6)
            ).overlay(
                RoundedRectangle(cornerRadius: 6).strokeBorder(
                    page == store.page ? TDColor.hairlineBorder : .clear)
            )
            .contentShape(Rectangle())
        }.buttonStyle(TactileButtonStyle())
    }
    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItemGroup {
            Segments(
                options: ranges,
                selection: Binding(
                    get: { if case .custom = store.filter.timeRange { nil } else { store.filter.timeRange } },
                    set: { if let range = $0 { store.filter.timeRange = range } else { custom = true } }
                ))
            Spacer()
            AgentPicker(store: store)
            Menu {
                ForEach(CostMode.allCases, id: \.self) { m in Button(m.label) { store.filter.costMode = m } }
            } label: {
                Text(store.filter.costMode == .hide ? "Hide Cost" : "Cost: \(store.filter.costMode.label)")
            }.fixedSize()
            RefreshButton(store: store)
        }
    }
}
private struct CustomRangeSheet: View {
    @Environment(\.dismiss) var dismiss
    @State private var start: Date
    @State private var end: Date
    let apply: (TimeRange) -> Void
    init(current: TimeRange, apply: @escaping (TimeRange) -> Void) {
        self.apply = apply
        let cal = Calendar.current
        if case .custom(let a, let b) = current {
            _start = State(initialValue: a)
            _end = State(initialValue: cal.date(byAdding: .day, value: -1, to: b) ?? b)
        } else {
            _start = State(initialValue: cal.startOfDay(for: .now))
            _end = State(initialValue: .now)
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Heading("Custom date range")
            DatePicker("Start date", selection: $start, displayedComponents: .date)
            DatePicker("End date", selection: $end, displayedComponents: .date)
            if invalid {
                Text("End date must be on or after start date.").foregroundStyle(TDColor.statusExceeds)
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Apply range") {
                    let cal = Calendar.current
                    if let upper = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: end)) {
                        apply(.custom(start: cal.startOfDay(for: start), end: upper))
                        dismiss()
                    }
                }.disabled(invalid).keyboardShortcut(.defaultAction)
            }
        }.padding(20).frame(width: 360)
    }
    private var invalid: Bool {
        Calendar.current.compare(end, to: start, toGranularity: .day) == .orderedAscending
    }
}
