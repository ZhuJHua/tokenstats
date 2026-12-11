import SwiftUI
import TokenDeckCore

struct MainWindowView: View {
    @Bindable var store: AppStore
    @Environment(\.locale) private var locale
    @State private var custom = false
    private let ranges: [(TimeRange, String)] = [
        (.today, "Today"), (.last7d, "7D"), (.last30d, "30D"), (.allTime, "All"),
    ]
    var body: some View {
        NavigationSplitView {
            sidebar.navigationSplitViewColumnWidth(min: 186, ideal: 196, max: 240)
        } detail: {
            content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(TDColor.canvas)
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
                }
                .toolbar { if store.page != .settings { toolbar } }
                .tdHiddenWindowToolbarBackground()
        }
        .tint(TDColor.ink).foregroundStyle(TDColor.ink).navigationTitle("")
        .tdHiddenWindowToolbarBackground()
        .sheet(isPresented: $custom) {
            CustomRangeSheet(current: store.filter.timeRange) { store.filter.timeRange = $0 }
        }.frame(minWidth: 900, minHeight: 640)
    }
    @ViewBuilder private var content: some View {
        if store.page == .settings {
            VStack(alignment: .leading, spacing: 0) {
                Text(store.page.title(locale: locale)).font(.largeTitle.weight(.semibold))
                    .padding(.horizontal, 32).padding(.top, 12)
                Text(locale.text("TokenDeck preferences")).font(.caption.monospaced()).foregroundStyle(TDColor.sub)
                    .padding(.horizontal, 32).padding(.top, 4)
                SettingsView(store: store)
            }
        } else if store.page == .sessions, let snapshot = store.snapshot {
            VStack(alignment: .leading, spacing: 12) {
                header.padding(.horizontal, 32).padding(.top, 12)
                SessionsView(s: snapshot, store: store)
            }
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    if let s = store.snapshot {
                        switch store.page {
                        case .overview: OverviewView(s: s, store: store)
                        case .models: ModelsView(s: s, store: store)
                        case .trends: TrendsView(s: s, store: store)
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
            }
            .contentMargins(.horizontal, 32, for: .scrollContent)
            .contentMargins(.top, 12, for: .scrollContent)
            .contentMargins(.bottom, 28, for: .scrollContent)
            .scrollIndicators(.never)
            .id(store.page)
        }
    }
    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(store.page.title(locale: locale)).font(.largeTitle.weight(.semibold))
            if let s = store.snapshot {
                Text(TDFormat.dateRange(s.range, locale: locale)).font(.caption.monospaced()).foregroundStyle(
                    TDColor.sub)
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
                }.padding(8).background(TDColor.track, in: .rect(cornerRadius: 6))
            }
        }
    }
    private var sidebar: some View {
        List {
            ForEach(SectionPage.allCases.filter { $0 != .settings }, id: \.self) { page in
                sidebarRow(page)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 2, leading: 10, bottom: 2, trailing: 10))
            }
        }
        .listStyle(.sidebar)
        .scrollIndicators(.never)
        .safeAreaInset(edge: .top, spacing: 6) {
            HStack(spacing: 8) {
                TokenDeckMark().fill(TDColor.ink).frame(width: 22, height: 22)
                Text(verbatim: "TokenDeck").font(.title2.weight(.semibold))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .padding(.bottom, 6)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                sidebarRow(.settings)
                HStack(spacing: 6) {
                    Circle().fill(syncError ? TDColor.statusExceeds : TDColor.axis).frame(width: 5, height: 5)
                    TimelineView(.periodic(from: .now, by: 1)) { tick in
                        Text("ccusage · " + syncText(now: tick.date)).font(.caption2.monospacedDigit())
                            .foregroundStyle(TDColor.sub)
                            .lineLimit(1)
                    }
                }
                .padding(.horizontal, 10)
            }
            .padding(.horizontal, 10)
            .padding(.top, 8)
            .padding(.bottom, 14)
        }
    }
    private func sidebarRow(_ page: SectionPage) -> some View {
        let selected = store.page == page
        return Button {
            store.page = page
        } label: {
            HStack(spacing: 8) {
                Image(systemName: page.symbol)
                    .symbolRenderingMode(.monochrome)
                    .foregroundStyle(selected ? TDColor.ink : TDColor.sub)
                    .frame(width: 16)
                    .accessibilityHidden(true)
                Text(page.title(locale: locale))
                    .fontWeight(selected ? .medium : .regular)
                    .foregroundStyle(selected ? TDColor.ink : TDColor.sub)
                    .lineLimit(1)
            }
            .font(.body)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                selected ? TDColor.sidebarSelected : .clear,
                in: .rect(cornerRadius: 8)
            )
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
    private var syncError: Bool {
        if case .error = store.cli { return true }
        return store.cli == .missing || store.banner != nil
    }
    private func syncText(now: Date) -> String {
        if store.refreshing { return locale.text("Syncing…") }
        if syncError { return locale.text("Last sync issue") }
        guard let date = store.lastUpdated else { return locale.text("Waiting") }
        if now.timeIntervalSince(date) < 60 { return locale.text("Just synced") }
        return locale.format("Synced %@", TDFormat.age(since: date, now: now, locale: locale))
    }
    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        #if compiler(>=6.2)
        if #available(macOS 26, *) {
            ToolbarSpacer(.flexible)
        } else {
            ToolbarItem(placement: .automatic) { Spacer() }
        }
        #else
        ToolbarItem(placement: .automatic) { Spacer() }
        #endif
        ToolbarItem(placement: .primaryAction) {
            Picker(locale.text("Time range"), selection: $store.presetRange) {
                ForEach(ranges, id: \.0) { range, title in Text(locale.text(title)).tag(Optional(range)) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
        }
        ToolbarItem(placement: .primaryAction) {
            Menu {
                Button {
                    store.filter.timeRange = .thisMonth
                } label: {
                    if store.filter.timeRange == .thisMonth {
                        Label(locale.text("Month"), systemImage: "checkmark")
                    } else {
                        Text(locale.text("Month"))
                    }
                }
                Button {
                    custom = true
                } label: {
                    if case .custom = store.filter.timeRange {
                        Label(locale.text("Custom…"), systemImage: "checkmark")
                    } else {
                        Text(locale.text("Custom…"))
                    }
                }
            } label: {
                Label(
                    locale.text(store.filter.timeRange == .thisMonth ? "Month" : "Custom…"),
                    systemImage: "calendar"
                )
            }
            .help(locale.text("Custom date range"))
        }
        ToolbarItem(placement: .primaryAction) {
            AgentPicker(store: store)
        }
        ToolbarItem(placement: .primaryAction) {
            RefreshButton(store: store)
        }
    }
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
        }.padding(20).frame(width: 360).tint(TDColor.ink).foregroundStyle(TDColor.ink)
    }
    private var invalid: Bool {
        Calendar.current.compare(end, to: start, toGranularity: .day) == .orderedAscending
    }
}
