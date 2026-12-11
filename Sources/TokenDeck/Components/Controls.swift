import SwiftUI
import TokenDeckCore

extension View {
    func card(_ padding: CGFloat = TDSpacing.card) -> some View {
        self.padding(padding).frame(maxWidth: .infinity, alignment: .leading).background(
            TDColor.cardSurface, in: RoundedRectangle(cornerRadius: TDRadius.card)
        )
        .overlay(RoundedRectangle(cornerRadius: TDRadius.card).strokeBorder(TDColor.hairlineBorder))
    }
    func numeric(_ size: CGFloat = 11, _ weight: Font.Weight = .regular) -> some View {
        font(TDTypography.mono(size, weight))
    }
}
struct Heading: View {
    let title: String, subtitle: String
    init(_ title: String, _ subtitle: String = "") {
        self.title = title
        self.subtitle = subtitle
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(TDTypography.card)
            if !subtitle.isEmpty { Text(subtitle).font(.caption).foregroundStyle(TDColor.secondaryText) }
        }
    }
}
struct Tag: View {
    let text: String
    var ink = TDColor.secondaryText, fill = TDColor.controlSurface
    init(_ text: String, _ ink: Color = TDColor.secondaryText, _ fill: Color = TDColor.controlSurface) {
        self.text = text
        self.ink = ink
        self.fill = fill
    }
    var body: some View {
        Text(text).numeric(10, .medium).lineLimit(1).padding(.horizontal, 6).padding(.vertical, 3)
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
    var window: String {
        start.formatted(date: .omitted, time: .shortened) + " – "
            + end.formatted(date: .omitted, time: .shortened)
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
            Text(state.0).font(.caption.weight(.medium))
        }.padding(.trailing, 6).padding(2).background(state.1.opacity(0.10), in: Capsule()).overlay(
            Capsule().strokeBorder(state.1.opacity(0.18)))
    }
}
struct Age: View {
    let date: Date?
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { tick in
            Text(date.map { TDFormat.age(since: $0, now: tick.date) } ?? "—").numeric(10)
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
    let text: String
    init(_ text: String = "No usage in this period.") { self.text = text }
    var body: some View {
        Text(text).foregroundStyle(TDColor.secondaryText).padding(30).frame(maxWidth: .infinity)
    }
}
struct RefreshButton: View {
    let store: AppStore
    @Environment(\.accessibilityReduceMotion) var reduced
    var body: some View {
        Button {
            store.refresh(manual: true)
        } label: {
            TimelineView(.animation(minimumInterval: 1 / 24, paused: !store.refreshing || reduced)) { tick in
                Image(systemName: "arrow.clockwise").rotationEffect(
                    .degrees(
                        store.refreshing && !reduced
                            ? tick.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1)
                                * 360 : 0)
                ).frame(width: 27, height: 27)
            }
        }.buttonStyle(TactileButtonStyle()).help("Refresh usage (⌘R)").accessibilityLabel("Refresh usage")
    }
}
struct Segments<T: Hashable>: View {
    let options: [(T, String)]
    @Binding var selection: T
    var body: some View {
        HStack(spacing: 1) {
            ForEach(options, id: \.0) { value, name in
                Button {
                    selection = value
                } label: {
                    Text(name).numeric(10, selection == value ? .semibold : .regular).fixedSize().padding(
                        .horizontal, 6
                    ).padding(.vertical, 4).background(
                        selection == value ? TDColor.activeSurface : .clear,
                        in: RoundedRectangle(cornerRadius: 4))
                }.buttonStyle(TactileButtonStyle()).accessibilityAddTraits(
                    selection == value ? .isSelected : [])
            }
        }.padding(2).background(TDColor.controlSurface, in: RoundedRectangle(cornerRadius: 6))
    }
}
struct AgentPicker: View {
    @Bindable var store: AppStore
    var compact = false
    var body: some View {
        Menu {
            Button("All Agents") { store.filter.agent = nil }
            ForEach(store.snapshot?.availableAgents ?? [], id: \.id) { a in
                Button(a.displayName) { store.filter.agent = a.id }
            }
        } label: {
            Label(
                store.filter.agent.map(DashboardProjector.agentName) ?? (compact ? "All" : "All Agents"),
                systemImage: "cpu")
        }.lineLimit(1).frame(maxWidth: compact ? 84 : nil).fixedSize(horizontal: !compact, vertical: true)
            .controlSize(.small)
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
    let n: Int
    init(_ n: Int) { self.n = n }
    var body: some View {
        Text(TDFormat.tokens(n)).numeric().frame(maxWidth: .infinity, alignment: .trailing).help(
            n.formatted())
    }
}
