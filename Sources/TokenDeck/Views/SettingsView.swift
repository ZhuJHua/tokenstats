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
    @State private var tab = 0
    var body: some View {
        VStack(spacing: 12) {
            Segments(
                options: [
                    (0, "Data source"), (1, "Cost and budget"), (2, "Appearance"), (3, "System preferences"),
                ],
                selection: $tab, title: "Settings")
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if tab == 0 {
                        source
                    } else if tab == 1 {
                        Heading("Cost and budget", "creditcard")
                        Text(locale.text("Choose how ccusage reports spend.")).foregroundStyle(TDColor.sub)
                        Picker(locale.text("Default cost mode (--mode)"), selection: $store.prefs.cost) {
                            ForEach(CostMode.allCases, id: \.self) { Text(locale.text($0.label)).tag($0) }
                        }
                        Divider()
                        LabeledContent(locale.text("Daily budget")) {
                            Text(locale.text("USD"))
                            TextField(locale.text("Daily budget"), value: $store.prefs.budget, format: .number)
                                .frame(width: 112).textFieldStyle(.roundedBorder)
                        }
                        Text(locale.text("USD threshold for the cost trend chart.")).foregroundStyle(TDColor.sub)
                    } else if tab == 2 {
                        Heading("Appearance and language", "paintpalette")
                        Picker(locale.text("Language"), selection: $store.prefs.language) {
                            ForEach(AppLanguage.allCases) { language in
                                Text(language.title(locale: locale)).tag(language)
                            }
                        }
                        Picker(locale.text("Appearance"), selection: $store.prefs.appearance) {
                            ForEach(Appearance.allCases, id: \.self) { Text(locale.text($0.rawValue)).tag($0) }
                        }.pickerStyle(.segmented)
                        HStack {
                            Brand().frame(width: 44, height: 44)
                            Text(verbatim: "TokenDeck").font(.title2.bold())
                            Spacer()
                            ForEach(0..<4, id: \.self) { i in
                                Circle().fill(TDColor.model(i)).frame(width: 20, height: 20)
                            }
                        }.panel()
                    } else {
                        system
                    }
                }.panel(22).frame(maxWidth: 720).padding(.horizontal, 20).frame(maxWidth: .infinity)
            }.scrollIndicators(.never)
        }.padding(.vertical, 18).background(TDColor.canvas).tint(TDColor.iris)
            .toggleStyle(.switch).monospacedDigit().onAppear {
                path = store.prefs.path
                login = SMAppService.mainApp.status
            }.onChange(of: store.prefs.path) { path = store.prefs.path }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) {
                _ in login = SMAppService.mainApp.status
            }
    }

    @ViewBuilder private var source: some View {
        HStack {
            Heading("CLI status & version", "terminal")
            Spacer()
            if store.refreshing { ProgressView().controlSize(.small) }
            Button(locale.text("Test Connection")) {
                if store.prefs.executable == .custom { store.prefs.path = path }
                store.retry()
            }.buttonStyle(.borderedProminent).tint(TDColor.action).disabled(store.refreshing)
        }
        VStack(alignment: .leading, spacing: 5) {
            Text(store.engine(locale: locale)).bold().foregroundStyle(
                store.syncWarning == nil ? TDColor.jade : TDColor.ember)
            Text(resolvedPath).font(.callout.monospaced()).textSelection(.enabled)
            if let message = store.banner ?? store.toast { Text(locale.text(message)) }
            if let detail = store.bannerDetail {
                Text(detail).font(.caption.monospaced()).textSelection(.enabled)
            }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(12).background(
            TDColor.track, in: .rect(cornerRadius: 10))
        LabeledContent(locale.text("Executable mode")) { choice($store.prefs.executable, title: "Executable mode") }
        if store.prefs.executable == .custom {
            HStack {
                TextField(locale.text("Custom executable path"), text: $path)
                    .textFieldStyle(.roundedBorder).onSubmit { store.prefs.path = path }
                Button(locale.text("Browse…"), action: store.browse)
            }
        } else if store.prefs.executable == .auto {
            Text(locale.text("Auto-detect searches local installations and package runners.")).foregroundStyle(
                TDColor.sub)
        }
        Divider()
        LabeledContent(locale.text("Refresh interval")) {
            Segments(
                options: [(30, "30s"), (60, "1m"), (300, "5m"), (0, "Manual")],
                selection: $store.prefs.interval, title: "Refresh interval")
        }
        Toggle(locale.text("Offline mode (--offline)"), isOn: $store.prefs.offline)
        Text(locale.text("Use the CLI’s bundled pricing snapshot.")).foregroundStyle(TDColor.sub)
    }

    @ViewBuilder private var system: some View {
        Heading("Menu bar & system", "menubar.rectangle")
        LabeledContent(locale.text("Menu bar label")) {
            HStack(spacing: 4) {
                Image(nsImage: TokenDeckMark.template)
                Text(store.menuText).font(.callout)
            }.padding(6).background(TDColor.track, in: .capsule)
            choice($store.prefs.menuLabel, title: "Menu bar label")
        }
        Toggle(locale.text("Show menu bar item"), isOn: $store.prefs.showMenu)
        Toggle(locale.text("Menu Bar Only / Hide Dock Icon"), isOn: $store.prefs.hideDock).disabled(
            !store.prefs.showMenu)
        if !store.prefs.showMenu { Text(locale.text("Requires the menu bar item.")).foregroundStyle(TDColor.sub) }
        Divider()
        Toggle(
            locale.text("Launch at login"),
            isOn: Binding(get: { login == .enabled || login == .requiresApproval }, set: toggleLogin)
        )
        .disabled(loginBusy || login == .notFound)
        Text(locale.text(loginMessage)).foregroundStyle(TDColor.sub)
        if login == .requiresApproval {
            Button(locale.text("Approve in System Settings")) { SMAppService.openSystemSettingsLoginItems() }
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
}
extension CostMode { var label: String { self == .hide ? "Hide Cost" : rawValue.capitalized } }
