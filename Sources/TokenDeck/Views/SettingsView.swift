import ServiceManagement
import SwiftUI
import TokenDeckCore

struct SettingsView: View {
    @Environment(\.locale) private var locale
    @Bindable var store: AppStore
    @State private var login = SMAppService.mainApp.status
    @State private var loginBusy = false
    @State private var loginError: String?
    @State private var limit = ""
    @State private var path = ""
    private var validLimit: Int? { limit.isEmpty ? 0 : Int(limit).flatMap { $0 >= 0 ? $0 : nil } }
    var body: some View {
        Form {
            Section(locale.text("Data source")) {
                if let message = store.toast ?? store.banner {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(locale.text(message)).font(.caption).foregroundStyle(.secondary)
                        if store.toast == nil, let detail = store.bannerDetail {
                            Text(detail).font(.caption.monospaced()).foregroundStyle(.secondary).lineLimit(3)
                                .textSelection(.enabled).help(detail)
                        }
                    }
                }
                row("Executable mode", "Auto-detect searches local installations and package runners.") {
                    choice($store.prefs.executable, title: "Executable mode")
                }
                if store.prefs.executable == .custom {
                    row("Custom executable path", "Select the ccusage executable.") {
                        TextField("/path/to/ccusage", text: $path).font(.caption.monospacedDigit()).frame(
                            maxWidth: 200
                        ).onSubmit {
                            store.prefs.path = path
                        }
                        Button(locale.text("Browse…")) {
                            let panel = NSOpenPanel()
                            panel.canChooseDirectories = false
                            panel.allowsMultipleSelection = false
                            if panel.runModal() == .OK, let url = panel.url {
                                path = url.path
                                store.prefs.path = path
                            }
                        }
                    }
                }
                row("CLI status & version", resolvedPath) {
                    Tag(store.engine(locale: locale))
                    Button(locale.text("Test Connection")) {
                        if store.prefs.executable == .custom { store.prefs.path = path }
                        store.retry()
                    }
                }
                row("Refresh interval", "Refresh automatically while your Mac is awake.") {
                    Segments(
                        options: [(30, "30s"), (60, "1m"), (300, "5m"), (0, "Manual")],
                        selection: $store.prefs.interval, title: "Refresh interval")
                }
                row("Offline mode (--offline)", "Use the CLI’s bundled pricing snapshot.") {
                    Toggle(locale.text("Offline mode (--offline)"), isOn: $store.prefs.offline).labelsHidden()
                }
            }
            Section(locale.text("Billing and limits")) {
                row("Default cost mode (--mode)", "Choose how ccusage reports spend.") {
                    Picker(locale.text("Cost"), selection: $store.prefs.cost) {
                        ForEach(CostMode.allCases, id: \.self) { Text(locale.text($0.label)).tag($0) }
                    }.labelsHidden().fixedSize()
                }
                row("5h block token limit", "Leave blank or enter 0 for the historical maximum.") {
                    VStack(alignment: .trailing) {
                        TextField(locale.text("Historical max"), text: $limit).font(.caption.monospacedDigit())
                            .frame(width: 128).onChange(
                                of: limit
                            ) { if let validLimit { store.prefs.limit = validLimit } }
                        if validLimit == nil {
                            Text(locale.text("Enter a positive integer or 0.")).foregroundStyle(
                                TDColor.statusExceeds
                            )
                            .font(.caption)
                        }
                    }
                }
                row("Daily budget", "USD threshold for the cost trend chart.") {
                    TextField("USD", value: $store.prefs.budget, format: .number).font(.caption.monospacedDigit())
                        .frame(width: 95)
                }
            }
            Section(locale.text("Appearance and language")) {
                Picker(locale.text("Language"), selection: $store.prefs.language) {
                    ForEach(AppLanguage.allCases) { language in
                        Text(language.title(locale: locale)).tag(language)
                    }
                }
                Picker(locale.text("Appearance"), selection: $store.prefs.appearance) {
                    ForEach(Appearance.allCases, id: \.self) { Text(locale.text($0.rawValue)).tag($0) }
                }.pickerStyle(.segmented)
            }
            Section(locale.text("System preferences")) {
                row("Menu bar label", "") {
                    TokenDeckMark().fill(TDColor.ink).frame(width: 18, height: 18)
                    Text(store.menuText).font(.caption.monospacedDigit())
                    choice($store.prefs.menuLabel, title: "Menu bar label")
                }
                row("Show menu bar item", "") {
                    Toggle(locale.text("Show menu bar item"), isOn: $store.prefs.showMenu).labelsHidden()
                }
                row("Menu Bar Only / Hide Dock Icon", "Requires the menu bar item.") {
                    Toggle(locale.text("Menu Bar Only / Hide Dock Icon"), isOn: $store.prefs.hideDock)
                        .labelsHidden().disabled(!store.prefs.showMenu)
                }
                row("Launch at login", loginMessage) {
                    if login == .requiresApproval {
                        Button(locale.text("Approve in System Settings")) {
                            SMAppService.openSystemSettingsLoginItems()
                        }
                    }
                    Toggle(
                        locale.text("Launch at login"),
                        isOn: Binding(
                            get: { login == .enabled || login == .requiresApproval }, set: toggleLogin)
                    ).labelsHidden().disabled(loginBusy || login == .notFound)
                }
                row("Global shortcut", "Reserved shortcut (display only)") { Tag("⌥⌘T") }
            }
        }.formStyle(.grouped).scrollIndicators(.never).tint(TDColor.ink).toggleStyle(.switch).controlSize(.small).onAppear {
            path = store.prefs.path
            limit = store.prefs.limit == 0 ? "" : String(store.prefs.limit)
            login = SMAppService.mainApp.status
        }.onChange(of: store.prefs.path) { _, newValue in
            if path != newValue { path = newValue }
        }.onChange(of: store.prefs.limit) { _, newValue in
            let formatted = newValue == 0 ? "" : String(newValue)
            if limit != formatted { limit = formatted }
        }.onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) {
            _ in login = SMAppService.mainApp.status
        }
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
    private func row<Control: View>(_ title: String, _ subtitle: String, @ViewBuilder control: () -> Control)
        -> some View
    {
        LabeledContent {
            HStack { control() }
        } label: {
            Text(locale.text(title))
            if !subtitle.isEmpty {
                Text(locale.text(subtitle)).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
            }
        }
    }
}
extension CostMode { var label: String { self == .hide ? "Hide Cost" : rawValue.capitalized } }
