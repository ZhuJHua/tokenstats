import SwiftUI

@main struct TokenDeckApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @Bindable private var store = AppStore.shared
    var body: some Scene {
        Window("TokenDeck", id: "dashboard") {
            MainWindowView(store: store).preferredColorScheme(store.prefs.appearance.scheme)
        }.defaultSize(width: 1220, height: 780).windowToolbarStyle(.unified).commands {
            DashboardCommands(store: store)
        }
        MenuBarExtra(isInserted: $store.prefs.showMenu) {
            MenuBarPopoverView(store: store).preferredColorScheme(store.prefs.appearance.scheme)
        } label: {
            Image(nsImage: TokenDeckMark.template)
            if !store.menuText.isEmpty { Text(store.menuText).numeric() }
        }.menuBarExtraStyle(.window)
        Settings {
            ScrollView {
                VStack(alignment: .leading) {
                    Heading("Settings", "Local preferences and system integration")
                    SettingsView(store: store)
                    if let message = store.toast ?? store.banner { Text(message).font(.caption) }
                }.padding(18)
            }.frame(width: 640, height: 600).preferredColorScheme(store.prefs.appearance.scheme)
        }
    }
}
private struct DashboardCommands: Commands {
    let store: AppStore
    @Environment(\.openWindow) var open
    var body: some Commands {
        CommandGroup(after: .toolbar) {
            Button("Refresh usage") { store.refresh(manual: true) }.keyboardShortcut("r")
            Button("Open Dashboard") { AppDelegate.dashboard(open) }.keyboardShortcut("d")
            Button("Find Sessions") {
                store.page = .sessions
                store.searchFocus += 1
                AppDelegate.dashboard(open)
            }.keyboardShortcut("f")
        }
        CommandGroup(replacing: .appSettings) {
            Button("Settings…") {
                store.page = .settings
                AppDelegate.dashboard(open)
            }.keyboardShortcut(",")
        }
    }
}
