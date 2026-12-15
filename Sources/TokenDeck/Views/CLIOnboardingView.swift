import SwiftUI
import TokenDeckCore

struct CLIOnboardingView: View {
    let store: AppStore
    @Environment(\.locale) private var locale
    @State private var copied: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Brand().frame(width: 54, height: 54)
            Text(locale.text(store.banner ?? "Connection failed")).font(.title.bold())
            Text(locale.text("TokenDeck reads local AI coding usage via the open-source ccusage CLI."))
            if let detail = store.bannerDetail {
                Text(detail).font(.caption.monospaced()).foregroundStyle(TDColor.warning).textSelection(.enabled)
            }
            ForEach(["npm i -g ccusage", "bun i -g ccusage", "brew install ccusage"], id: \.self) { command in
                HStack {
                    Image(systemName: "terminal").foregroundStyle(TDColor.secondary)
                    Text(command).font(.body.monospaced()).textSelection(.enabled)
                    Spacer()
                    Button(
                        locale.text("Copy install command"),
                        systemImage: copied == command ? "checkmark" : "doc.on.doc"
                    ) {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(command, forType: .string)
                        copied = command
                    }.labelStyle(.iconOnly).help(locale.text("Copy install command"))
                }.padding(10).background(TDColor.track, in: .rect(cornerRadius: 10))
            }
            HStack {
                Button(locale.text("Retry Detection"), action: store.retry).buttonStyle(.borderedProminent)
                    .foregroundStyle(TDColor.buttonInk).tint(
                        TDColor.accent)
                Button(locale.text("Browse…"), action: store.browse)
                Button(locale.text("Use bunx / npx Fallback")) {
                    store.prefs.executable = .auto
                    store.retry()
                }
            }.disabled(store.refreshing)
        }.panel(26).frame(maxWidth: 530)
    }
}
