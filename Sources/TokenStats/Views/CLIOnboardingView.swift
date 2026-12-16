import SwiftUI

struct CLIOnboardingView: View {
    let store: AppStore
    @Environment(\.locale) private var locale

    var body: some View {
        ContentUnavailableView {
            Label(locale.text(store.syncWarning ?? "Engine unavailable"), systemImage: "exclamationmark.triangle")
        } description: {
            Text(store.bannerDetail ?? locale.text("TokenStats couldn’t start its built-in ccusage engine."))
                .textSelection(.enabled)
        } actions: {
            Button(locale.text("Retry"), action: store.retry)
                .buttonStyle(.borderedProminent).disabled(store.refreshing)
        }
    }
}
