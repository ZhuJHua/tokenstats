import SwiftUI
import TokenStatsCore

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        Self.applyPolicy(AppStore.shared.prefs)
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(
            self, selector: #selector(sleep), name: NSWorkspace.willSleepNotification, object: nil)
        center.addObserver(
            self, selector: #selector(wake), name: NSWorkspace.didWakeNotification, object: nil)
        Task { await AppStore.shared.start() }
    }
    @objc private func sleep() { AppStore.shared.sleep(true) }
    @objc private func wake() { AppStore.shared.sleep(false) }
    static func applyPolicy(_ p: Preferences) {
        NSApp?.setActivationPolicy(p.hideDock && p.showMenu ? .accessory : .regular)
    }
    static func dashboard(_ open: OpenWindowAction) {
        NSApp.activate(ignoringOtherApps: true)
        open(id: "dashboard")
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        !AppStore.shared.prefs.showMenu
    }
}
