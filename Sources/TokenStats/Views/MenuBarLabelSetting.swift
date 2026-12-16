import SwiftUI
import TokenStatsCore

struct MenuBarLabelSetting: View {
    @Environment(\.locale) private var locale
    @Bindable var store: AppStore

    private var preview: String {
        guard store.popSnapshot == nil else { return store.menuText }
        let sample = MenuBarLabelFormatter.sample
        return MenuBarLabelFormatter.format(
            style: store.prefs.menuLabel, today: sample, resolvedTodayCost: sample.cost,
            costVisible: store.prefs.cost != .hide && store.filter.costMode != .hide, locale: locale)
    }

    var body: some View {
        let text = preview
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 12) {
                Text(locale.text("Menu bar label"))
                Spacer()
                if store.popSnapshot == nil && !text.isEmpty {
                    Text(locale.text("Sample")).font(.caption).foregroundStyle(TDColor.secondary)
                }
                HStack(spacing: 4) {
                    Image(nsImage: TokenStatsMark.template).renderingMode(.template)
                    if !text.isEmpty { Text(text).font(.caption.monospacedDigit()).lineLimit(1) }
                }
                .padding(.horizontal, 9).padding(.vertical, 3)
                .background(TDColor.track, in: .capsule)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(locale.text("Menu bar preview"))
                .accessibilityValue(text.isEmpty ? locale.text(MenuBarLabelStyle.iconOnly.localizationKey) : text)
                Picker(locale.text("Menu bar label"), selection: $store.prefs.menuLabel) {
                    ForEach(MenuBarLabelStyle.allCases) { style in
                        Text(locale.text(style.localizationKey)).tag(style)
                    }
                }.labelsHidden().fixedSize()
            }
            if store.prefs.cost == .hide {
                Text(locale.text("When costs are hidden, cost labels show tokens instead."))
                    .font(.caption).foregroundStyle(TDColor.secondary)
            }
        }.padding(.vertical, 10).frame(minHeight: 48)
    }
}
