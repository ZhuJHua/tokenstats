import SwiftUI
import TokenDeckCore

struct MainWindowView: View {
    @Bindable var store: AppStore
    @Environment(\.locale) private var locale
    @State private var custom = false
    private let ranges: [(TimeRange, String)] = [
        (.today, "Today"), (.last7d, "7D"), (.last30d, "30D"), (.thisMonth, "Month"), (.allTime, "All"),
    ]
    var body: some View {
        NavigationSplitView {
            sidebar.navigationSplitViewColumnWidth(min: 178, ideal: 210, max: 240)
        } detail: {
            content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(TDColor.windowBackground)
                .inspector(isPresented: $store.isInspectorPresented) {
                    Group {
                        if let item = store.inspection {
                            InspectorView(item: item, costs: store.snapshot?.costVisible == true) {
                                store.inspection = nil
                            }
                        }
                    }.inspectorColumnWidth(min: 300, ideal: 340, max: 400)
                }
                .overlay(alignment: .bottom) {
                    if let toast = store.toast {
                        Text(locale.text(toast)).padding(10).background(.regularMaterial, in: .capsule).padding()
                    }
                }.toolbar { toolbar }
        }.navigationTitle("").sheet(isPresented: $custom) {
            CustomRangeSheet(current: store.filter.timeRange) { store.filter.timeRange = $0 }
        }.frame(minWidth: 900, minHeight: 640)
    }
    @ViewBuilder private var content: some View {
        if store.page == .settings {
            SettingsView(store: store)
        } else if store.page == .sessions, let snapshot = store.snapshot {
            VStack(alignment: .leading, spacing: 12) {
                header.padding([.horizontal, .top], 20)
                SessionsView(s: snapshot, store: store)
            }
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    if let s = store.snapshot {
                        switch store.page {
                        case .overview: OverviewView(s: s, store: store)
                        case .models: ModelsView(s: s, store: store)
                        case .trends: TrendsView(s: s, store: store)
                        case .blocks: BillingBlocksView(s: s)
                        default: EmptyView()
                        }
                    } else if store.cli == .missing {
                        CLIOnboardingView(store: store)
                    } else if store.refreshing || store.banner == nil {
                        ProgressView(locale.text("Reading local usage…"))
                    } else {
                        ContentUnavailableView {
                            Label(locale.text("Connection failed"), systemImage: "terminal")
                        } actions: {
                            Button(locale.text("Retry connection")) { store.retry() }
                        }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.contentMargins(.all, 20, for: .scrollContent).id(store.page)
        }
    }
    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(store.page.title(locale: locale)).font(.title.bold())
            if let s = store.snapshot {
                Label(
                    TDFormat.dateRange(s.range, locale: locale) + " · "
                        + (store.filter.agent.map(DashboardProjector.agentName) ?? locale.text("All Agents")),
                    systemImage: "calendar"
                ).foregroundStyle(.secondary)
            }
            if let banner = store.banner {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Label(locale.text(banner), systemImage: "exclamationmark.triangle")
                        Spacer()
                        Button(locale.text("Dismiss")) { store.dismissBanner() }
                    }
                    if let detail = store.bannerDetail {
                        Text(detail).font(.caption.monospaced()).foregroundStyle(.secondary).lineLimit(3)
                            .textSelection(.enabled).help(detail)
                    }
                }.padding(8).background(TDColor.warningSoftFill, in: .rect(cornerRadius: 6))
            }
        }
    }
    private var sidebar: some View {
        List(selection: $store.page) {
            Section(locale.text("sidebar.workspace")) {
                ForEach(SectionPage.allCases.filter { $0 != .settings }, id: \.self) { page in
                    let label = Label(page.title(locale: locale), systemImage: page.symbol)
                    if page == .blocks, let value = store.snapshot?.activeBlock?.currentPercentOfLimit {
                        label.badge(Text(percent(value))).tag(page)
                    } else {
                        label.tag(page)
                    }
                }
            }
            Section(locale.text("sidebar.system")) {
                Label(SectionPage.settings.title(locale: locale), systemImage: SectionPage.settings.symbol).tag(
                    SectionPage.settings)
            }
        }.listStyle(.sidebar).safeAreaInset(edge: .top) {
            Label {
                Text("TokenDeck").font(.title2.bold())
            } icon: {
                TokenDeckMark().fill(TDColor.brandAccent).frame(width: 26, height: 26)
            }.frame(maxWidth: .infinity, alignment: .leading).padding()
        }.safeAreaInset(edge: .bottom) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    LivePill(store: store)
                    Spacer()
                    Age(date: store.lastUpdated)
                }
                Label(store.engine(locale: locale), systemImage: "terminal")
                let agents = store.snapshot?.availableAgents ?? []
                Label(
                    L10n.agentSummary(count: agents.count, singleName: agents.first?.displayName, locale: locale),
                    systemImage: "cpu")
            }.font(.caption).padding()
        }
    }
    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItemGroup {
            Picker(locale.text("Time range"), selection: $store.presetRange) {
                ForEach(ranges, id: \.0) { range, title in Text(locale.text(title)).tag(Optional(range)) }
            }.pickerStyle(.segmented).labelsHidden().fixedSize()
            Button(locale.text("Custom"), systemImage: "calendar") { custom = true }
                .labelStyle(.titleAndIcon).fixedSize().tint(isCustom ? Color.accentColor : nil)
            AgentPicker(store: store)
            Menu {
                ForEach(CostMode.allCases, id: \.self) { mode in
                    Button(locale.text(mode.label)) { store.filter.costMode = mode }
                }
            } label: {
                Label(
                    store.filter.costMode == .hide
                        ? locale.text("Hide Cost")
                        : locale.format("Cost: %@", locale.text(store.filter.costMode.label)),
                    systemImage: "dollarsign.circle")
            }.labelStyle(.titleAndIcon).fixedSize()
            RefreshButton(store: store)
        }
    }
    private var isCustom: Bool { if case .custom = store.filter.timeRange { true } else { false } }
}
private struct CustomRangeSheet: View {
    @Environment(\.locale) private var locale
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
            DatePicker(locale.text("Start date"), selection: $start, displayedComponents: .date)
            DatePicker(locale.text("End date"), selection: $end, displayedComponents: .date)
            if invalid {
                Text(locale.text("End date must be on or after start date.")).foregroundStyle(
                    TDColor.statusExceeds)
            }
            HStack {
                Spacer()
                Button(locale.text("Cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(locale.text("Apply range")) {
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
