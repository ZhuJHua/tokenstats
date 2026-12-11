import SwiftUI
import TokenDeckCore

extension View {
    func dashboardCard(_ padding: CGFloat = TDSpacing.card) -> some View {
        self.padding(padding).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).background(
            TDColor.paper, in: RoundedRectangle(cornerRadius: TDRadius.card)
        )
        .overlay(RoundedRectangle(cornerRadius: TDRadius.card).strokeBorder(TDColor.line))
    }
}
struct Heading: View {
    @Environment(\.locale) private var locale
    @ScaledMetric(relativeTo: .title3) private var size: CGFloat = 18
    let title: String
    init(_ title: String) { self.title = title }
    var body: some View {
        Text(locale.text(title)).font(.system(size: size, weight: .semibold)).foregroundStyle(TDColor.ink)
            .accessibilityAddTraits(.isHeader)
    }
}
struct Tag: View {
    @Environment(\.locale) private var locale
    let text: String
    var ink = TDColor.sub, fill = TDColor.track
    init(_ text: String, _ ink: Color = TDColor.sub, _ fill: Color = TDColor.track) {
        self.text = text
        self.ink = ink
        self.fill = fill
    }
    var body: some View {
        Text(locale.text(text)).font(.caption.monospacedDigit()).lineLimit(1).padding(.horizontal, 6).padding(
            .vertical, 3
        )
        .foregroundStyle(ink).background(fill, in: RoundedRectangle(cornerRadius: 5))
    }
}
extension BlockSummary {
    var severity: CCUsageLimitState? {
        guard let limit, limit > 0 else { return status }
        if totalTokens > limit { return .exceeds }
        if let projectedTokens { return projectedTokens > limit ? .warning : .ok }
        return status
    }
    func window(locale: Locale) -> String {
        TDFormat.shortTime(start, locale: locale) + " – " + TDFormat.shortTime(end, locale: locale)
    }
}
struct Rail: View {
    let fraction: Double, color: Color
    var height: CGFloat = 2
    var body: some View {
        Rectangle().fill(TDColor.track).overlay {
            Rectangle().fill(color).scaleEffect(x: max(0, min(1, fraction)), y: 1, anchor: .leading)
        }.frame(height: height).accessibilityHidden(true)
    }
}
struct EmptyState: View {
    @Environment(\.locale) private var locale
    let text: String
    init(_ text: String = "No usage in this period.") { self.text = text }
    var body: some View {
        ContentUnavailableView { Label(locale.text(text), systemImage: "chart.bar") }
    }
}
struct RefreshButton: View {
    @Environment(\.locale) private var locale
    let store: AppStore
    var body: some View {
        Button(locale.text("Refresh usage"), systemImage: "arrow.clockwise") { store.refresh(manual: true) }
            .labelStyle(.iconOnly).help(locale.text("Refresh usage")).keyboardShortcut("r")
    }
}
struct Segments<T: Hashable>: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.locale) private var locale
    let options: [(T, String)]
    @Binding var selection: T
    let title: String
    var body: some View {
        TDGlassContainer {
            HStack(spacing: 1) {
                ForEach(options, id: \.0) { value, name in
                    Button {
                        selection = value
                    } label: {
                        Text(locale.text(name)).font(.caption).padding(.horizontal, 8).padding(.vertical, 4)
                            .background(selection == value ? TDColor.paper : .clear, in: .capsule)
                    }.buttonStyle(.plain).accessibilityAddTraits(selection == value ? .isSelected : [])
                }
            }.animation(TDMotion.standard(reduced), value: selection).fixedSize().padding(3).tdGlass(
                interactive: true)
        }.accessibilityElement(children: .contain).accessibilityLabel(locale.text(title))
    }
}
struct AgentPicker: View {
    @Environment(\.locale) private var locale
    @Bindable var store: AppStore
    var body: some View {
        Menu {
            Button(locale.text("All Agents")) { store.filter.agent = nil }
            ForEach(store.snapshot?.availableAgents ?? [], id: \.id) { a in
                Button(a.displayName) { store.filter.agent = a.id }
            }
        } label: {
            Label(
                store.filter.agent.map(DashboardProjector.agentName)
                    ?? locale.text("All Agents"),
                systemImage: "cpu")
        }.labelStyle(.titleAndIcon).fixedSize()
    }
}
struct CountCell: View {
    @Environment(\.locale) private var locale
    let n: Int
    init(_ n: Int) { self.n = n }
    var body: some View {
        Text(TDFormat.tokens(n)).font(.caption.monospacedDigit()).frame(maxWidth: .infinity, alignment: .trailing)
            .help(
                n.formatted(.number.locale(locale)))
    }
}
