import Charts
import SwiftUI
import TokenDeckCore

struct KPICardView<Detail: View>: View {
    let title: String, symbol: String, value: String, footer: String
    @ViewBuilder let detail: Detail
    @State private var hover = false
    @Environment(\.accessibilityReduceMotion) var reduced
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: symbol).font(.system(size: 11, weight: .medium)).foregroundStyle(
                TDColor.secondaryText)
            Text(value).numeric(26, .medium).tracking(-1.2).lineLimit(1).minimumScaleFactor(0.7)
            detail
            Spacer(minLength: 0)
            Text(footer).numeric(10).foregroundStyle(TDColor.secondaryText).lineLimit(2)
        }.frame(maxWidth: .infinity, minHeight: 108, alignment: .leading).card(12).offset(
            y: hover && !reduced ? -2 : 0
        ).shadow(color: .black.opacity(hover && !reduced ? 0.12 : 0), radius: 12, y: 4).onHover { hover = $0 }
            .animation(TDMotion.standard(reduced), value: hover).accessibilityElement(children: .combine)
    }
}
