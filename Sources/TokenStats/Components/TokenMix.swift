import SwiftUI
import TokenStatsCore

struct TokenMix: View {
    let usage: UsageAmount
    @Environment(\.locale) private var locale

    var body: some View {
        let known = [usage.input, usage.output, usage.cacheRead, usage.cacheWrite]
        let subtotal = known.reduce(0, +)
        let total = Double(max(1, usage.totalTokens, subtotal))
        let amounts = usage.totalTokens > subtotal ? known + [usage.totalTokens - subtotal] : known
        let labels = ["Input", "Output", "Cache read", "Cache write", "Other"]
        let colors = [TDColor.accent, TDColor.slate, TDColor.bar, TDColor.cache, TDColor.tertiary]
        VStack(alignment: .leading, spacing: 15) {
            Heading("Token breakdown")
            GeometryReader { proxy in
                HStack(spacing: 0) {
                    ForEach(amounts.indices, id: \.self) { i in
                        colors[i].frame(width: proxy.size.width * Double(amounts[i]) / total)
                    }
                }.background(TDColor.track).clipShape(.capsule)
            }.frame(height: 9).background(TDColor.track, in: .capsule).accessibilityHidden(true)
            ForEach(amounts.indices, id: \.self) { i in
                HStack {
                    Circle().fill(colors[i]).frame(width: 9, height: 9)
                    Text(locale.text(labels[i])).foregroundStyle(TDColor.secondary)
                    Spacer()
                    Text(TDFormat.tokens(amounts[i])).fontWeight(.semibold).help(amounts[i].formatted())
                    Text(TDFormat.percent(Double(amounts[i]) * 100 / total))
                        .font(.caption).foregroundStyle(TDColor.secondary).frame(width: 52, alignment: .trailing)
                }.accessibilityElement(children: .combine)
            }
        }
    }
}
