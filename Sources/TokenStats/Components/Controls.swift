import AppKit
import SwiftUI
import TokenStatsCore

struct Brand: View {
    var body: some View {
        TokenStatsMark().fill(TDColor.accent).accessibilityHidden(true)
    }
}

extension View {
    func panel(_ vertical: CGFloat = 18, horizontal: CGFloat = 22) -> some View {
        padding(.vertical, vertical).padding(.horizontal, horizontal)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 15).fill(TDColor.surface)
                    .shadow(color: TDColor.shadow, radius: 2, y: 1)
            }.overlay { RoundedRectangle(cornerRadius: 15).strokeBorder(TDColor.border).allowsHitTesting(false) }
    }

    func readout(_ size: CGFloat = 31, minimumScale: CGFloat = 0.55) -> some View {
        font(.system(size: size, weight: .bold)).tracking(-1.2).monospacedDigit()
            .lineLimit(1).minimumScaleFactor(minimumScale)
    }

    func rowHover() -> some View { modifier(RowHover()) }

    func toolPill(active: Bool = false, iconOnly: Bool = false) -> some View {
        font(.system(size: 12, weight: .medium))
            .foregroundStyle(active ? TDColor.accent : TDColor.ink)
            .padding(.horizontal, iconOnly ? 0 : 13)
            .frame(width: iconOnly ? 32 : nil, height: 32)
            .background(active ? TDColor.tint : .clear, in: .capsule)
            .tdGlass(Capsule(), interactive: true).contentShape(.capsule).fixedSize()
    }
}

private struct RowHover: ViewModifier {
    @State private var hovered = false
    func body(content: Content) -> some View {
        content.contentShape(.rect)
            .background(hovered ? TDColor.hover : .clear, in: .rect(cornerRadius: 7))
            .onHover { hovered = $0 }
    }
}

struct Hairline: View {
    var body: some View { TDColor.grid.frame(height: 1).accessibilityHidden(true) }
}

struct Heading: View {
    @Environment(\.locale) private var locale
    let key: String
    var range: Range<Date>?
    var trailing = false
    init(_ key: String, range: Range<Date>? = nil, trailing: Bool = false) {
        self.key = key
        self.range = range
        self.trailing = trailing
    }
    var body: some View {
        HStack(spacing: 13) {
            Text(locale.text(key)).font(.system(size: 15, weight: .semibold)).tracking(-0.2)
                .foregroundStyle(TDColor.ink).accessibilityAddTraits(.isHeader)
            if trailing { Spacer() }
            if let range {
                Text(TDFormat.dateRange(range, locale: locale))
                    .font(.system(size: 11.5)).foregroundStyle(TDColor.secondary)
            }
        }.lineLimit(1)
    }
}

struct Segments<T: Hashable>: View {
    @Environment(\.locale) private var locale
    let options: [(T, String)]
    @Binding var selection: T
    let title: String
    var compact = true
    var mini = false

    var body: some View {
        HStack(spacing: 1) {
            ForEach(options.indices, id: \.self) { i in
                let selected = selection == options[i].0
                Button {
                    selection = options[i].0
                } label: {
                    Text(locale.text(options[i].1))
                        .font(.system(size: mini ? 11 : 12, weight: selected ? .semibold : .medium))
                        .padding(.horizontal, mini ? 9 : compact ? 11 : 13)
                        .frame(height: compact ? 22 : 26)
                        .foregroundStyle(selected ? TDColor.ink : TDColor.secondary)
                        .background {
                            if selected {
                                Capsule().fill(TDColor.surface).strokeBorder(TDColor.border)
                                    .shadow(color: .black.opacity(0.08), radius: 4, y: 1)
                            }
                        }.contentShape(.capsule)
                }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
            }
        }.padding(3).background(TDColor.hover, in: .capsule)
            .tdGlass(Capsule()).fixedSize()
            .accessibilityElement(children: .contain).accessibilityLabel(locale.text(title))
    }
}

struct EmptyState: View {
    @Environment(\.locale) private var locale
    var key: String
    init(_ key: String = "No usage in this period.") { self.key = key }
    var body: some View {
        Label(locale.text(key), systemImage: "chart.bar.xaxis")
            .foregroundStyle(TDColor.secondary).frame(maxWidth: .infinity).padding(.vertical, 24)
    }
}

struct GaugeLine: View {
    let fraction: Double
    let color: Color
    var height: CGFloat = 4
    var body: some View {
        GeometryReader { proxy in
            Capsule().fill(TDColor.track).overlay(alignment: .leading) {
                Capsule().fill(color).frame(width: proxy.size.width * min(1, max(0, fraction)))
            }
        }.frame(height: height).accessibilityHidden(true)
    }
}

struct DayStepper: View {
    let date: Date
    let isToday: Bool
    let onStep: (Int) -> Void
    var showDate = true
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(spacing: 2) {
            Button {
                onStep(-1)
            } label: {
                ToolIcon.chevronLeft.frame(width: 13, height: 13)
                    .frame(width: 24, height: 24)
                    .foregroundStyle(TDColor.secondary)
                    .rowHover()
            }
            .buttonStyle(.plain)
            .accessibilityLabel(locale.text("Previous day"))
            .help(locale.text("Previous day") + "  ⌘[")

            if showDate {
                Text(TDFormat.fullDate(date, locale: locale))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(TDColor.ink)
                    .padding(.horizontal, 4)
                    .lineLimit(1)
                    .fixedSize()
            }

            Button {
                onStep(1)
            } label: {
                ToolIcon.chevronRight.frame(width: 13, height: 13)
                    .frame(width: 24, height: 24)
                    .foregroundStyle(isToday ? TDColor.tertiary.opacity(0.45) : TDColor.secondary)
                    .rowHover()
            }
            .buttonStyle(.plain)
            .disabled(isToday)
            .accessibilityLabel(locale.text("Next day"))
            .help(locale.text("Next day") + "  ⌘]")
        }
        .fixedSize()
    }
}

extension View {
    @ViewBuilder func interactivePointer(_ enabled: Bool = true) -> some View {
        if #available(macOS 15.0, *) {
            pointerStyle(enabled ? .link : .default)
        } else {
            modifier(LegacyPointerCursor(enabled: enabled))
        }
    }
}

private struct LegacyPointerCursor: ViewModifier {
    let enabled: Bool
    @State private var hovered = false
    @State private var pushed = false

    private func sync() {
        let shouldPush = enabled && hovered
        if shouldPush && !pushed {
            NSCursor.pointingHand.push()
            pushed = true
        } else if !shouldPush && pushed {
            NSCursor.pop()
            pushed = false
        }
    }

    func body(content: Content) -> some View {
        content
            .onHover { inside in
                hovered = inside
                sync()
            }
            .onChange(of: enabled) { sync() }
            .onDisappear {
                hovered = false
                sync()
            }
    }
}

extension UsageAmount {
    var cached: Int { cacheRead + cacheWrite }
    var direct: Int { input + output }
    var ioLabel: String { TDFormat.tokens(input) + " / " + TDFormat.tokens(output) }
    func metric(costs: Bool, locale: Locale) -> String {
        costs ? locale.money(cost) : TDFormat.tokens(totalTokens)
    }
}
extension AppStore {
    func costs(_ snapshot: DashboardSnapshot) -> Bool {
        filter.costMode != .hide && prefs.cost != .hide && snapshot.costVisible
    }
}
