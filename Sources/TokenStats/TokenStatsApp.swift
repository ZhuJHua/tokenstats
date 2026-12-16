import SwiftUI
import TokenStatsCore

@main struct TokenStatsApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @Bindable private var store = AppStore.shared
    var body: some Scene {
        Window("TokenStats", id: "dashboard") {
            MainWindowView(store: store).environment(\.locale, store.effectiveLocale).preferredColorScheme(
                store.prefs.appearance.scheme)
        }.defaultSize(width: 1140, height: 720).windowToolbarStyle(.unified(showsTitle: false)).commands {
            DashboardCommands(store: store)
        }
        MenuBarExtra(isInserted: $store.prefs.showMenu) {
            MenuBarPopoverView(store: store).environment(\.locale, store.effectiveLocale).preferredColorScheme(
                store.prefs.appearance.scheme)
        } label: {
            let text = store.menuText
            Image(nsImage: TokenStatsMark.template)
            if !text.isEmpty { Text(text).font(.caption.monospacedDigit()) }
        }.menuBarExtraStyle(.window)
        Settings {
            SettingsView(store: store).padding(.top, 18).background(TDColor.canvas).frame(width: 620, height: 560)
                .environment(\.locale, store.effectiveLocale)
                .preferredColorScheme(store.prefs.appearance.scheme)
        }
    }
}
private struct DashboardCommands: Commands {
    let store: AppStore
    @Environment(\.openWindow) var open
    @Environment(\.openSettings) private var openSettings
    var body: some Commands {
        CommandGroup(after: .toolbar) {
            Button(L10n.string("Refresh usage", locale: store.effectiveLocale)) { store.refresh(manual: true) }
                .keyboardShortcut("r")
            Button(L10n.string("Open Dashboard", locale: store.effectiveLocale)) { AppDelegate.dashboard(open) }
                .keyboardShortcut("d")
            Button(L10n.string("Find Sessions", locale: store.effectiveLocale)) {
                store.page = .sessions
                store.searchFocus += 1
                AppDelegate.dashboard(open)
            }.keyboardShortcut("f")
        }
        CommandGroup(replacing: .appSettings) {
            Button(L10n.string("Settings…", locale: store.effectiveLocale)) {
                openSettings()
            }.keyboardShortcut(",")
        }
    }
}
