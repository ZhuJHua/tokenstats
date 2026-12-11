import ServiceManagement
import SwiftUI
import TokenDeckCore

struct CLIOnboardingView: View {
    @Environment(\.locale) private var locale
    let store: AppStore
    @State private var copied: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ContentUnavailableView {
                Label(locale.text("ccusage CLI not found"), systemImage: "terminal")
            } description: {
                Text(locale.text("TokenDeck reads local AI coding usage via the open-source ccusage CLI."))
            }
            ForEach(["npm i -g ccusage", "bun i -g ccusage", "brew install ccusage"], id: \.self) { command in
                HStack {
                    Text(command).font(.body.monospacedDigit()).textSelection(.enabled)
                    Spacer()
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(command, forType: .string)
                        copied = command
                    } label: {
                        Label(
                            locale.text("Copy install command"),
                            systemImage: copied == command ? "checkmark" : "doc.on.doc"
                        ).labelStyle(.iconOnly)
                    }.help(locale.text("Copy install command"))
                }.padding(8).background(TDColor.controlSurface, in: RoundedRectangle(cornerRadius: 5))
            }
            HStack {
                Button(locale.text("Retry Detection")) { store.retry() }.buttonStyle(.borderedProminent)
                Button(locale.text("Use bunx / npx Fallback")) {
                    store.prefs.executable = .auto
                    store.retry()
                }
            }
            Button(locale.text("Configure Path in Settings…")) {
                store.page = .settings
                store.prefs.executable = .custom
            }
        }.dashboardCard(24).frame(maxWidth: 460).task(id: copied) {
            if copied != nil {
                do {
                    try await Task.sleep(for: .seconds(2))
                    copied = nil
                } catch {}
            }
        }
    }
}
