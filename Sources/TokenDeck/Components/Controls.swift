import SwiftUI
import TokenDeckCore

extension View {
    func dashboardCard(_ padding: CGFloat = TDSpacing.card) -> some View {
        self.padding(padding).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).background(
            TDColor.cardSurface, in: RoundedRectangle(cornerRadius: TDRadius.card)
        )
        .overlay(RoundedRectangle(cornerRadius: TDRadius.card).strokeBorder(TDColor.hairlineBorder))
    }
}
struct Heading: View {
    @Environment(\.locale) private var locale
    let title: String, subtitle: String
    init(_ title: String, _ subtitle: String = "") {
        self.title = title
        self.subtitle = subtitle
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(locale.text(title)).font(.headline)
            if !subtitle.isEmpty { Text(locale.text(subtitle)).font(.caption).foregroundStyle(.secondary) }
        }
    }
}
struct Tag: View {
    @Environment(\.locale) private var locale
    let text: String
    var ink = TDColor.secondaryText, fill = TDColor.controlSurface
    init(_ text: String, _ ink: Color = TDColor.secondaryText, _ fill: Color = TDColor.controlSurface) {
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
struct ProvenancePill: View {
    let value: PricingProvenance
    var body: some View {
        if value == .stored {
            Tag("Stored", TDColor.brandAccent, TDColor.accentSoftFill)
        } else {
            Tag(String(describing: value).capitalized)
        }
    }
}
struct StatusPill: View {
    let block: BlockSummary
    var body: some View {
        switch block.severity {
        case .ok: Tag("✓ OK", TDColor.brandAccent, TDColor.accentSoftFill)
        case .warning: Tag("WARNING", TDColor.tokenCacheWrite, TDColor.warningSoftFill)
        case .exceeds: Tag("EXCEEDS LIMIT", TDColor.statusExceeds, TDColor.dangerSoftFill)
        default: Tag("Limit unavailable")
        }
    }
}
extension BlockSummary {
    var severity: CCUsageLimitState? {
        guard let limit, limit > 0 else { return status }
        if totalTokens > limit { return .exceeds }
        if let projectedTokens { return projectedTokens > limit ? .warning : .ok }
        return status
    }
    var color: Color {
        switch severity {
        case .exceeds: TDColor.statusExceeds
        case .warning: TDColor.tokenCacheWrite
        default: TDColor.tokenCacheRead
        }
    }
    func window(locale: Locale) -> String {
        TDFormat.shortTime(start, locale: locale) + " – " + TDFormat.shortTime(end, locale: locale)
    }
}
struct LiveDot: View {
    var color = TDColor.tokenCacheRead
    @Environment(\.accessibilityReduceMotion) var reduced
    var body: some View {
        TimelineView(.animation(minimumInterval: 0.15, paused: reduced)) { t in
            Circle().fill(color).frame(width: 7, height: 7).padding(3).background(
                color.opacity(0.12), in: Circle()
            ).opacity(reduced ? 1 : 0.8 + 0.2 * cos(t.date.timeIntervalSinceReferenceDate * .pi / 3))
        }
    }
}
struct LivePill: View {
    @Environment(\.locale) private var locale
    let store: AppStore
    var state: (String, Color) {
        if store.refreshing { return ("Syncing…", TDColor.tokenCacheWrite) }
        if store.cli == .missing { return ("CLI Missing", TDColor.statusExceeds) }
        if case .error = store.cli { return ("CLI error", TDColor.statusExceeds) }
        if store.banner != nil { return ("Last sync issue", TDColor.tokenCacheWrite) }
        return store.lastUpdated == nil ? ("Waiting", TDColor.tertiaryText) : ("Live", TDColor.brandAccent)
    }
    var body: some View {
        HStack(spacing: 3) {
            LiveDot(color: state.1)
            Text(locale.text(state.0)).font(.caption)
        }.padding(.trailing, 6).padding(2).background(state.1.opacity(0.10), in: Capsule()).overlay(
            Capsule().strokeBorder(state.1.opacity(0.18)))
    }
}
struct Age: View {
    @Environment(\.locale) private var locale
    let date: Date?
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { tick in
            Text(date.map { TDFormat.age(since: $0, now: tick.date, locale: locale) } ?? "—").font(
                .caption.monospacedDigit())
        }
    }
}
struct Rail: View {
    let fraction: Double, color: Color
    var height: CGFloat = 5
    var body: some View {
        GeometryReader { g in
            RoundedRectangle(cornerRadius: 3).fill(TDColor.controlSurface).overlay(alignment: .leading) {
                RoundedRectangle(cornerRadius: 3).fill(color).frame(
                    width: g.size.width * max(0, min(1, fraction)))
            }
        }.frame(height: height)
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
    @Environment(\.locale) private var locale
    let options: [(T, String)]
    @Binding var selection: T
    let title: String
    var body: some View {
        Picker(locale.text(title), selection: $selection) {
            ForEach(options, id: \.0) { value, name in Text(locale.text(name)).tag(value) }
        }.pickerStyle(.segmented).labelsHidden().fixedSize()
    }
}
struct AgentPicker: View {
    @Environment(\.locale) private var locale
    @Bindable var store: AppStore
    var compact = false
    var body: some View {
        Menu {
            Button(locale.text("All Agents")) { store.filter.agent = nil }
            ForEach(store.snapshot?.availableAgents ?? [], id: \.id) { a in
                Button(a.displayName) { store.filter.agent = a.id }
            }
        } label: {
            Label(
                store.filter.agent.map(DashboardProjector.agentName)
                    ?? locale.text(compact ? "All" : "All Agents"),
                systemImage: "cpu")
        }.labelStyle(.titleAndIcon).fixedSize()
    }
}
extension UsageAmount {
    var split: [(String, Int, Color)] {
        [
            ("Input", input, TDColor.tokenInput), ("Output", output, TDColor.tokenOutput),
            ("Cache read", cacheRead, TDColor.tokenCacheRead),
            ("Cache write", cacheWrite, TDColor.tokenCacheWrite),
        ]
    }
}

struct TactileButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isFocused) private var focused
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.overlay {
            if focused {
                RoundedRectangle(cornerRadius: 5).stroke(TDColor.tokenInput, lineWidth: 2).padding(-2)
            }
        }.scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .animation(TDMotion.standard(reduceMotion), value: configuration.isPressed)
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
