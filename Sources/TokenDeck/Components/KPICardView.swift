import Charts
import SwiftUI
import TokenDeckCore

struct KPICardView<Detail: View>: View {
    @Environment(\.locale) private var locale
    let title: String, symbol: String, value: String, footer: String
    @ViewBuilder let detail: Detail
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(locale.text(title), systemImage: symbol).font(.subheadline).foregroundStyle(.secondary)
                .lineLimit(1)
            Text(locale.text(value)).font(.title.bold().monospacedDigit()).lineLimit(1).minimumScaleFactor(0.7)
            VStack(spacing: 2) { detail }.frame(height: 26)
            Spacer(minLength: 4)
            Text(locale.text(footer)).font(.caption.monospacedDigit()).foregroundStyle(.secondary).lineLimit(
                2, reservesSpace: true)
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).dashboardCard(12)
            .accessibilityElement(children: .combine)
    }
}
