import ServiceManagement
import SwiftUI
import TokenDeckCore

struct SettingsView: View {
    @Environment(\.locale) private var locale
    @Bindable var store: AppStore
    @State private var login = SMAppService.mainApp.status
    @State private var loginBusy = false
    @State private var loginError: String?
    @State private var path = ""
    @State private var budgetDraft = 0.0
    @FocusState private var pathFocused: Bool
    @FocusState private var budgetFocused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 15) {
                group("Data source") { source }
                group("Cost and budget") { budget }
                group("Appearance and language") { appearance }
                group("sidebar.system") { system }
            }.padding(.horizontal, 32).padding(.bottom, 32)
        }.scrollIndicators(.never).background(TDColor.canvas).foregroundStyle(TDColor.ink)
            .tint(TDColor.accent).labeledContentStyle(SettingLabel()).toggleStyle(.switch).monospacedDigit()
            .onAppear {
                store.reprojectIfDayChanged()
                path = store.prefs.path
                budgetDraft = store.prefs.budget
                login = SMAppService.mainApp.status
            }
            .onDisappear {
                commitPath()
                commitBudget()
            }
            .onChange(of: store.prefs.path) { path = store.prefs.path }
            .onChange(of: store.prefs.budget) { budgetDraft = store.prefs.budget }
            .onChange(of: pathFocused) { if !pathFocused { commitPath() } }
            .onChange(of: budgetFocused) { if !budgetFocused { commitBudget() } }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) {
                _ in
                store.reprojectIfDayChanged()
                login = SMAppService.mainApp.status
            }
    }

    private func group<Content: View>(_ key: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(locale.text(key)).font(.system(size: 13, weight: .semibold)).foregroundStyle(TDColor.secondary)
                .padding(.leading, 12).accessibilityAddTraits(.isHeader)
            VStack(spacing: 0, content: content).panel(0, horizontal: 16)
        }
    }

    private func settingSwitch(_ key: String, _ state: Binding<Bool>) -> some View {
        LabeledContent(locale.text(key)) {
            Toggle(locale.text(key), isOn: state).labelsHidden().controlSize(.small)
        }
    }

    private func commitPath() {
        if store.prefs.executable == .custom && store.prefs.path != path { store.prefs.path = path }
    }

    private func commitBudget() {
        guard budgetDraft.isFinite, budgetDraft >= 0 else {
            budgetDraft = store.prefs.budget
            return
        }
        if store.prefs.budget != budgetDraft { store.prefs.budget = budgetDraft }
    }

    @ViewBuilder private var source: some View {
        LabeledContent(locale.text("ccusage CLI")) {
            choice($store.prefs.executable, title: "ccusage CLI")
        }.frame(minHeight: 48)
        if store.prefs.executable == .custom {
            Hairline()
            HStack {
                TextField(locale.text("Custom executable path"), text: $path)
                    .textFieldStyle(.roundedBorder).focused($pathFocused).onSubmit(commitPath)
                Button(locale.text("Browse…"), action: store.browse)
            }.frame(minHeight: 48)
        }
        Hairline()
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(store.engine(locale: locale))
                if case .ready = store.cli {
                    Text(resolvedPath).font(.caption.monospaced()).textSelection(.enabled)
                }
                if let message = store.syncWarning {
                    Text(locale.text(message)).foregroundStyle(TDColor.warning)
                } else if let toast = store.toast {
                    Text(locale.text(toast))
                }
                if let detail = store.bannerDetail {
                    Text(detail).font(.caption.monospaced()).textSelection(.enabled)
                }
            }.font(.system(size: 12)).foregroundStyle(TDColor.secondary).padding(.vertical, 8)
            Spacer()
            if store.refreshing { ProgressView().controlSize(.mini) }
            Button(locale.text("Test Connection")) {
                commitPath()
                store.retry()
            }.buttonStyle(.plain).foregroundStyle(TDColor.accent).disabled(store.refreshing)
        }.frame(minHeight: 48)
        Hairline()
        LabeledContent(locale.text("Refresh interval")) {
            Segments(
                options: [(30, "30s"), (60, "1m"), (300, "5m"), (0, "Manual")],
                selection: $store.prefs.interval, title: "Refresh interval")
        }.frame(minHeight: 48)
        Hairline()
        settingSwitch("Offline mode (--offline)", $store.prefs.offline)
            .help(locale.text("Use the CLI’s bundled pricing snapshot.")).frame(minHeight: 48)
    }

    @ViewBuilder private var budget: some View {
        LabeledContent(locale.text("Cost mode")) {
            Segments(
                options: CostMode.allCases.map { ($0, $0.label) }, selection: $store.prefs.cost, title: "Cost mode"
            )
        }.frame(minHeight: 48)
        if store.prefs.cost != .hide {
            Hairline()
            HStack {
                Text(locale.text("Daily budget"))
                if let today = store.globalTodayCost, let day = store.globalTodayDate,
                    DashboardProjector.calendar().isDateInToday(day), store.prefs.budget > 0
                {
                    Text(locale.format("Used today %@", TDFormat.percent(today * 100 / store.prefs.budget)))
                        .foregroundStyle(TDColor.secondary).font(.system(size: 12))
                }
                Spacer()
                Text(verbatim: "$")
                TextField(locale.text("Daily budget"), value: $budgetDraft, format: .number)
                    .frame(width: 96).textFieldStyle(.roundedBorder).focused($budgetFocused).onSubmit(commitBudget)
            }.frame(minHeight: 48)
        }
        Hairline()
        pricing
    }

    private var pricing: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(locale.text("Pricing & models"))
                Group {
                    if let date = store.pricingSyncedAt {
                        TimelineView(.periodic(from: .now, by: 30)) { context in
                            Text(locale.format("Synced %d models · %@", store.pricingModelCount,
                                               TDFormat.age(since: date, now: context.date, locale: locale)))
                        }
                    } else {
                        Text(locale.text("Built-in snapshot"))
                    }
                }.font(.system(size: 12)).foregroundStyle(TDColor.secondary)
                if let error = store.pricingError {
                    Text(error.summary(locale: locale)).font(.system(size: 12)).foregroundStyle(TDColor.warning)
                }
            }.padding(.vertical, 10)
            Spacer()
            if store.refreshingPricing {
                ProgressView().controlSize(.mini).accessibilityLabel(locale.text("Refresh pricing & models"))
            }
            Button(locale.text("Refresh pricing & models"), action: store.refreshPricingCatalog)
                .buttonStyle(.plain).foregroundStyle(TDColor.accent).disabled(store.refreshingPricing)
        }.frame(minHeight: 48)
    }

    @ViewBuilder private var appearance: some View {
        LabeledContent(locale.text("Appearance")) {
            Segments(
                options: [(Appearance.light, "Light"), (.dark, "Dark"), (.system, "System")],
                selection: $store.prefs.appearance, title: "Appearance")
        }.frame(minHeight: 48)
        Hairline()
        LabeledContent(locale.text("Language")) {
            Picker(locale.text("Language"), selection: $store.prefs.language) {
                ForEach([AppLanguage.zhHans, .en, .system]) { language in
                    Text(language.title(locale: locale)).tag(language)
                }
            }.labelsHidden().fixedSize()
        }.frame(minHeight: 48)
    }

    @ViewBuilder private var system: some View {
        HStack {
            Text(locale.text("Menu bar label"))
            Spacer()
            HStack(spacing: 4) {
                Image(nsImage: TokenDeckMark.template).renderingMode(.template).accessibilityHidden(true)
                if !store.menuText.isEmpty { Text(store.menuText).font(.callout) }
            }.padding(6).background(TDColor.track, in: .capsule)
            Picker(locale.text("Menu bar label"), selection: $store.prefs.menuLabel) {
                Text(locale.text(store.prefs.cost == .hide ? "Today tokens" : "Today Cost")).tag(
                    MenuBarLabelStyle.todayCost)
                Text(locale.text("Icon Only")).tag(MenuBarLabelStyle.iconOnly)
            }.labelsHidden().fixedSize()
        }.frame(minHeight: 48)
        Hairline()
        settingSwitch("Show menu bar item", $store.prefs.showMenu).frame(minHeight: 48)
        Hairline()
        settingSwitch("Menu Bar Only / Hide Dock Icon", $store.prefs.hideDock)
            .disabled(!store.prefs.showMenu).frame(minHeight: 48)
        Hairline()
        VStack(alignment: .leading, spacing: 5) {
            settingSwitch(
                "Launch at login",
                Binding(get: { login == .enabled || login == .requiresApproval }, set: toggleLogin)
            )
            .disabled(loginBusy || login == .notFound)
            Text(locale.text(loginMessage)).font(.system(size: 12)).foregroundStyle(TDColor.secondary)
            if login == .requiresApproval {
                Button(locale.text("Approve in System Settings")) { SMAppService.openSystemSettingsLoginItems() }
            }
        }.padding(.vertical, 10)
    }
    private var resolvedPath: String {
        if case .ready(let command, _) = store.cli { return command.executableURL.path }
        return locale.text(store.banner ?? "Detecting executable")
    }
    private var loginMessage: String {
        if let loginError { return loginError }
        switch login {
        case .enabled: return "Enabled"
        case .notRegistered: return "Start TokenDeck when you sign in."
        case .requiresApproval: return "Approval required in Login Items."
        case .notFound: return "Requires the bundled TokenDeck.app."
        @unknown default: return "Status unavailable"
        }
    }
    private func toggleLogin(_ enable: Bool) {
        guard !loginBusy else { return }
        loginBusy = true
        Task {
            defer {
                login = SMAppService.mainApp.status
                loginBusy = false
            }
            do {
                if enable {
                    try SMAppService.mainApp.register()
                } else {
                    try await SMAppService.mainApp.unregister()
                }
                loginError = nil
            } catch { loginError = "Could not update login settings" }
        }
    }
    private func choice<T: CaseIterable & Hashable & RawRepresentable>(_ binding: Binding<T>, title: String)
        -> some View
    where T.RawValue == String {
        Picker(locale.text(title), selection: binding) {
            ForEach(Array(T.allCases), id: \.self) { Text(locale.text($0.rawValue)).tag($0) }
        }.labelsHidden().fixedSize()
    }
}
extension CostMode { var label: String { self == .hide ? "Hide Cost" : rawValue.capitalized } }

struct SettingLabel: LabeledContentStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack {
            configuration.label
            Spacer()
            configuration.content
        }
    }
}
