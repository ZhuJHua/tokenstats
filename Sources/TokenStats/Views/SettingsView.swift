import ServiceManagement
import SwiftUI
import TokenStatsCore

struct SettingsView: View {
    @Environment(\.locale) private var locale
    @Bindable var store: AppStore
    @State private var login = SMAppService.mainApp.status
    @State private var loginBusy = false
    @State private var loginError: String?
    @State private var editingBudget = false
    @State private var budgetText = ""
    @FocusState private var budgetFocused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 15) {
                group("Cost and budget") { budget }
                group("Appearance and language") { appearance }
                group("sidebar.system") { system }
            }.padding(.horizontal, 32).padding(.bottom, 32)
        }.scrollIndicators(.never).background(TDColor.canvas).foregroundStyle(TDColor.ink)
            .tint(TDColor.accent).labeledContentStyle(SettingLabel()).toggleStyle(.switch).monospacedDigit()
            .onAppear {
                store.reprojectIfDayChanged()
                login = SMAppService.mainApp.status
            }
            .onDisappear { if editingBudget { commitBudget() } }
            .onChange(of: store.prefs.cost) {
                if store.prefs.cost == .hide && editingBudget { commitBudget() }
            }
            .onChange(of: budgetFocused) { if editingBudget && !budgetFocused { commitBudget() } }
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

    private func commitBudget() {
        editingBudget = false
        guard let amount = Self.parseBudget(budgetText, locale: locale) else { return }
        if store.prefs.budget != amount { store.prefs.budget = amount }
    }

    static func parseBudget(_ text: String, locale: Locale) -> Double? {
        var number = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if number.hasPrefix("$") {
            number = number.dropFirst().trimmingCharacters(in: .whitespacesAndNewlines)
        }
        // Require a complete number. Double(_:format:) also accepts numeric prefixes like "12abc".
        let format = FloatingPointFormatStyle<Double>.number.locale(locale)
        guard let value = number.wholeMatch(of: format)?.output ?? Double(number),
              value.isFinite, value >= 0 else { return nil }
        let cents = (value * 100).rounded()
        return cents.isFinite ? cents / 100 : nil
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
                budgetControl
            }.frame(minHeight: 48)
        }
        Hairline()
        settingSwitch("Offline mode (--offline)", $store.prefs.offline)
            .help(locale.text("Use the built-in pricing snapshot for usage reports.")).frame(minHeight: 48)
        Hairline()
        pricing
    }

    @ViewBuilder private var budgetControl: some View {
        if editingBudget {
            Text(verbatim: "$")
            TextField(locale.text("Daily budget"), text: $budgetText)
                .frame(width: 88).textFieldStyle(.roundedBorder)
                .textContentType(nil).autocorrectionDisabled(true).focused($budgetFocused)
                .onSubmit(commitBudget)
                .onExitCommand { editingBudget = false }
                .onAppear { budgetFocused = true }
            Button(locale.text("Done"), action: commitBudget).controlSize(.small)
        } else {
            let amount = store.prefs.budget.formatted(.number.locale(locale).precision(.fractionLength(0...2)))
            Button {
                budgetText = amount
                editingBudget = true
            } label: {
                Text(verbatim: "$" + amount).monospacedDigit()
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(TDColor.canvas, in: .rect(cornerRadius: 7))
                    .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(TDColor.border) }
            }.buttonStyle(.plain).accessibilityLabel(locale.text("Edit daily budget"))
                .accessibilityValue("$" + amount).help(locale.text("Edit daily budget"))
            Stepper(locale.text("Daily budget"), onIncrement: {
                store.prefs.budget += 10
            }, onDecrement: {
                store.prefs.budget = max(0, store.prefs.budget - 10)
            }).labelsHidden().controlSize(.small).accessibilityValue("$" + amount)
        }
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
        MenuBarLabelSetting(store: store)
        Hairline()
        LabeledContent(locale.text("Refresh interval")) {
            Segments(
                options: [(30, "30s"), (60, "1m"), (300, "5m"), (0, "Manual")],
                selection: $store.prefs.interval, title: "Refresh interval")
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
                Binding(get: { login == .enabled || login == .requiresApproval }, set: { toggleLogin($0) })
            )
            .disabled(loginBusy || login == .notFound)
            Text(locale.text(loginMessage)).font(.system(size: 12)).foregroundStyle(TDColor.secondary)
            if login == .requiresApproval {
                Button(locale.text("Approve in System Settings")) { SMAppService.openSystemSettingsLoginItems() }
            }
        }.padding(.vertical, 10)
        Hairline()
        engine
    }

    private var engine: some View {
        let status = store.engine(locale: locale)
        return VStack(alignment: .leading, spacing: 4) {
            LabeledContent(locale.text("Engine")) {
                Text(status).foregroundStyle(TDColor.secondary)
                if store.syncWarning != nil {
                    Button(locale.text("Retry"), action: store.retry)
                        .buttonStyle(.plain).foregroundStyle(TDColor.accent).disabled(store.refreshing)
                }
            }
            if let warning = store.syncWarning, locale.text(warning) != status {
                Text(locale.text(warning)).font(.caption).foregroundStyle(TDColor.warning)
            }
            if let detail = store.bannerDetail {
                Text(detail).font(.caption.monospaced()).textSelection(.enabled)
            }
        }.padding(.vertical, 10).frame(minHeight: 48)
    }

    private var loginMessage: String {
        if let loginError { return loginError }
        switch login {
        case .enabled: return "Enabled"
        case .notRegistered: return "Start TokenStats when you sign in."
        case .requiresApproval: return "Approval required in Login Items."
        case .notFound: return "Requires the bundled TokenStats.app."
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
