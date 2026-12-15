import SwiftUI
import TokenDeckCore

struct Brand: View {
    var body: some View {
        TokenDeckMark().fill(
            LinearGradient(
                colors: [
                    Color(red: 0.41, green: 1, blue: 0.86),
                    Color(red: 0.67, green: 0.64, blue: 1),
                ], startPoint: .top, endPoint: .bottomTrailing)
        )
        .padding(6).background(TDColor.rail, in: .rect(cornerRadius: 11)).accessibilityHidden(true)
    }
}

extension View {
    func panel(_ inset: CGFloat = 18) -> some View {
        padding(inset).frame(maxWidth: .infinity, alignment: .leading)
            .background(TDColor.paper, in: .rect(cornerRadius: 17))
            .overlay { RoundedRectangle(cornerRadius: 17).strokeBorder(TDColor.line, lineWidth: 0.7) }
    }
    func readout() -> some View {
        font(.system(.title, design: .rounded, weight: .bold)).monospacedDigit()
            .lineLimit(1).minimumScaleFactor(0.55)
    }
}

struct Heading: View {
    @Environment(\.locale) private var locale
    let key: String
    let symbol: String
    init(_ key: String, _ symbol: String) {
        self.key = key
        self.symbol = symbol
    }
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).foregroundStyle(TDColor.iris).accessibilityHidden(true)
            Text(locale.text(key)).font(.headline)
        }
        .accessibilityAddTraits(.isHeader)
    }
}

struct Segments<T: Hashable>: View {
    @Environment(\.locale) private var locale
    let options: [(T, String)]
    @Binding var selection: T
    let title: String
    var body: some View {
        HStack(spacing: 2) {
            ForEach(options.indices, id: \.self) { i in
                let selected = selection == options[i].0
                Button {
                    selection = options[i].0
                } label: {
                    Text(locale.text(options[i].1))
                        .font(.callout.weight(.semibold)).padding(.horizontal, 10).padding(.vertical, 5)
                        .foregroundStyle(selected ? TDColor.iris : TDColor.sub)
                        .background(selected ? TDColor.paper : Color.clear, in: .rect(cornerRadius: 7))
                        .contentShape(.rect)
                }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
            }
        }.padding(3).background(TDColor.track, in: .rect(cornerRadius: 10)).fixedSize()
            .accessibilityElement(children: .contain).accessibilityLabel(locale.text(title))
    }
}

struct EmptyState: View {
    @Environment(\.locale) private var locale
    var key: String
    init(_ key: String = "No usage in this period.") { self.key = key }
    var body: some View {
        Label(locale.text(key), systemImage: "chart.bar.xaxis")
            .foregroundStyle(TDColor.sub).frame(maxWidth: .infinity).padding(.vertical, 24)
    }
}

struct GaugeLine: View {
    let fraction: Double
    let color: Color
    var body: some View {
        GeometryReader { proxy in
            Capsule().fill(TDColor.track).overlay(alignment: .leading) {
                Capsule().fill(color).frame(width: proxy.size.width * min(1, max(0, fraction)))
            }
        }.frame(height: 6).accessibilityHidden(true)
    }
}

extension AppStore {
    func costs(_ snapshot: DashboardSnapshot) -> Bool {
        filter.costMode != .hide && prefs.cost != .hide && snapshot.costVisible
    }
    func browse() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let path = panel.url?.path else { return }
        var next = prefs
        next.path = path
        next.executable = .custom
        if prefs == next { retry() } else { prefs = next }
    }
}
