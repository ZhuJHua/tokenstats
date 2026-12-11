import ServiceManagement
import SwiftUI
import TokenDeckCore

struct SettingsView: View {
    @Bindable var store: AppStore
    @State private var login = SMAppService.mainApp.status
    @State private var loginBusy = false
    @State private var loginError: String?
    @State private var limit = ""
    @State private var path = ""
    private var validLimit: Int? { limit.isEmpty ? 0 : Int(limit).flatMap { $0 >= 0 ? $0 : nil } }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 0) {
                Heading("Data source", "ccusage CLI")
                row("Executable mode", "Auto-detect searches local installations and package runners.") {
                    choice($store.prefs.executable)
                }
                if store.prefs.executable == .custom {
                    row("Custom executable path", "Select the ccusage executable.") {
                        TextField("/path/to/ccusage", text: $path).numeric().frame(maxWidth: 200).onSubmit {
                            store.prefs.path = path
                        }
                        Button("Browse…") {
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
                    Tag(store.engine)
                    Button("Test Connection") {
                        if store.prefs.executable == .custom { store.prefs.path = path }
                        store.retry()
                    }
                }
                row("Refresh interval", "Refresh automatically while your Mac is awake.") {
                    Segments(
                        options: [(30, "30s"), (60, "1m"), (300, "5m"), (0, "Manual")],
                        selection: $store.prefs.interval)
                }
            }.card()
            VStack(alignment: .leading, spacing: 0) {
                Heading("CLI options & limits")
                row("Offline mode (--offline)", "Use the CLI’s bundled pricing snapshot.") {
                    Toggle("", isOn: $store.prefs.offline).labelsHidden()
                }
                row("Default cost mode (--mode)", "Choose how ccusage reports spend.") {
                    Picker("Cost", selection: $store.prefs.cost) {
                        ForEach(CostMode.allCases, id: \.self) { Text($0.label).tag($0) }
                    }.labelsHidden().fixedSize()
                }
                row("5h block token limit", "Leave blank or enter 0 for the historical maximum.") {
                    VStack(alignment: .trailing) {
                        TextField("Historical max", text: $limit).numeric().frame(width: 128).onChange(
                            of: limit
                        ) { if let validLimit { store.prefs.limit = validLimit } }
                        if validLimit == nil {
                            Text("Enter a positive integer or 0.").foregroundStyle(TDColor.statusExceeds)
                                .font(.caption)
                        }
                    }
                }
                row("Daily budget", "USD threshold for the cost trend chart.") {
                    TextField("USD", value: $store.prefs.budget, format: .number).numeric().frame(width: 95)
                }
            }.card()
            VStack(alignment: .leading, spacing: 0) {
                Heading("Menu bar & system")
                row("Menu bar label", "") {
                    TokenDeckMark().frame(width: 18, height: 18)
                    Text(store.menuText).numeric()
                    choice($store.prefs.menuLabel)
                }
                row("Show menu bar item", "") { Toggle("", isOn: $store.prefs.showMenu).labelsHidden() }
                row("Menu Bar Only / Hide Dock Icon", "Requires the menu bar item.") {
                    Toggle("", isOn: $store.prefs.hideDock).labelsHidden().disabled(!store.prefs.showMenu)
                }
                row("Launch at login", loginMessage) {
                    if login == .requiresApproval {
                        Button("Approve in System Settings") { SMAppService.openSystemSettingsLoginItems() }
                    }
                    Toggle(
                        "",
                        isOn: Binding(
                            get: { login == .enabled || login == .requiresApproval }, set: toggleLogin)
                    ).labelsHidden().disabled(loginBusy || login == .notFound)
                }
                row("Global shortcut", "Reserved shortcut (display only)") { Tag("⌥⌘T") }
                row("Appearance", "") {
                    Segments(
                        options: Appearance.allCases.map { ($0, $0.rawValue) },
                        selection: $store.prefs.appearance)
                }
            }.card()
        }.toggleStyle(.switch).controlSize(.small).onAppear {
            path = store.prefs.path
            limit = store.prefs.limit == 0 ? "" : String(store.prefs.limit)
            login = SMAppService.mainApp.status
        }.onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) {
            _ in login = SMAppService.mainApp.status
        }
    }
    private var resolvedPath: String {
        if case .ready(let command, _) = store.cli { return command.executableURL.path }
        return store.banner ?? "Detecting executable"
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
            } catch { loginError = error.localizedDescription }
        }
    }
    private func choice<T: CaseIterable & Hashable & RawRepresentable>(_ binding: Binding<T>) -> some View
    where T.RawValue == String {
        Picker("Selection", selection: binding) {
            ForEach(Array(T.allCases), id: \.self) { Text($0.rawValue).tag($0) }
        }.labelsHidden().fixedSize()
    }
    private func row<Control: View>(_ title: String, _ subtitle: String, @ViewBuilder control: () -> Control)
        -> some View
    {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.system(size: 13, weight: .medium))
                    if !subtitle.isEmpty {
                        Text(subtitle).font(.caption).foregroundStyle(TDColor.secondaryText).textSelection(
                            .enabled)
                    }
                }
                Spacer(minLength: 8)
                control()
            }.padding(.vertical, 13)
            Divider()
        }
    }
}
extension CostMode { var label: String { self == .hide ? "Hide Cost" : rawValue.capitalized } }
