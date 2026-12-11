import ServiceManagement
import SwiftUI
import TokenDeckCore

struct CLIOnboardingView: View {
    let store: AppStore
    @State private var copied: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: "terminal").font(.system(size: 28)).foregroundStyle(TDColor.brandAccent)
            Heading(
                "ccusage CLI not found",
                "TokenDeck reads local AI coding usage via the open-source ccusage CLI.")
            ForEach(["npm i -g ccusage", "bun i -g ccusage", "brew install ccusage"], id: \.self) { command in
                HStack {
                    Text(command).numeric(12).textSelection(.enabled)
                    Spacer()
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(command, forType: .string)
                        copied = command
                    } label: {
                        Image(systemName: copied == command ? "checkmark" : "document.on.document")
                    }.help("Copy install command")
                }.padding(8).background(TDColor.controlSurface, in: RoundedRectangle(cornerRadius: 5))
            }
            HStack {
                Button("Retry Detection") { store.retry() }.buttonStyle(.borderedProminent)
                Button("Use bunx / npx Fallback") {
                    store.prefs.executable = .auto
                    store.retry()
                }
            }
            Button("Configure Path in Settings…") {
                store.page = .settings
                store.prefs.executable = .custom
            }
        }.card(24).frame(maxWidth: 460).task(id: copied) {
            if copied != nil {
                do {
                    try await Task.sleep(for: .seconds(2))
                    copied = nil
                } catch {}
            }
        }
    }
}
