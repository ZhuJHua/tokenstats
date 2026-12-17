import SwiftUI
import TokenStatsCore

struct LedgerColumn<Row: Sendable> {
    let title: String
    let width: CGFloat
    let comparator: KeyPathComparator<Row>
    let muted: (Row) -> Bool
    let value: (Row, Locale) -> String
    var subtitle: ((Row, Locale) -> String?)?

    init<T: Comparable>(
        _ title: String, _ width: CGFloat, _ key: KeyPath<Row, T> & Sendable,
        muted: @escaping (Row) -> Bool = { _ in false },
        subtitle: ((Row, Locale) -> String?)? = nil,
        value: @escaping (Row, Locale) -> String
    ) {
        self.title = title
        self.width = width
        self.comparator = KeyPathComparator(key, order: .reverse)
        self.muted = muted
        self.value = value
        self.subtitle = subtitle
    }
}

// Column weights are shared by the fixed header and the lazy rows.
struct Ledger<Row: Sendable, ID: Hashable>: View {
    let rows: [Row]
    let id: KeyPath<Row, ID>
    let columns: [LedgerColumn<Row>]
    @Binding var order: KeyPathComparator<Row>
    var sessions = false
    var empty = "No usage in this period."
    var inspect: ((Row) -> Void)?
    var isFocal: ((Row) -> Bool)?
    @Environment(\.locale) private var locale

    var body: some View {
        GeometryReader { geo in
            let scale = max(0, geo.size.width) / max(1, columns.reduce(0) { $0 + $1.width })
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    ForEach(columns, id: \.title) { column in
                        let active = column.comparator.keyPath == order.keyPath
                        let arrow = active ? (order.order == .forward ? " ↑" : " ↓") : ""
                        Button(locale.text(column.title) + arrow) {
                            var next = column.comparator
                            if active && order.order == .reverse { next.order = .forward }
                            order = next
                        }.buttonStyle(.plain)
                            .accessibilityValue(
                                active ? locale.text(order.order == .forward ? "Ascending" : "Descending") : ""
                            )
                            .frame(width: column.width * scale, alignment: alignment(column))
                    }
                }.font(.system(size: 12)).foregroundStyle(TDColor.secondary).frame(height: 34)
                Hairline()
                ScrollView {
                    LazyVStack(spacing: 0) {
                        if rows.isEmpty { EmptyState(empty) }
                        ForEach(rows, id: id) { row in
                            if let inspect {
                                Button {
                                    inspect(row)
                                } label: {
                                    cells(row, scale: scale).rowHover()
                                }
                                .buttonStyle(.plain)
                            } else {
                                cells(row, scale: scale).accessibilityElement(children: .combine)
                            }
                            Hairline()
                        }
                    }
                }.scrollIndicators(.never)
            }.lineLimit(1)
        }
    }

    private func alignment(_ column: LedgerColumn<Row>) -> Alignment {
        column.title == columns.first?.title ? .leading : .trailing
    }

    private func cells(_ row: Row, scale: CGFloat) -> some View {
        let focal = isFocal?(row) ?? false
        return HStack(spacing: 0) {
            ForEach(columns, id: \.title) { column in
                let value = column.value(row, locale)
                let first = column.title == columns.first?.title
                VStack(alignment: .leading, spacing: 2) {
                    Text(value).font(
                        sessions && first
                            ? .system(size: 12, design: .monospaced)
                            : .system(size: 13, weight: focal && first ? .medium : .regular)
                    )
                    .foregroundStyle(column.muted(row) ? TDColor.secondary : TDColor.ink)
                    .minimumScaleFactor(0.8)
                    .accessibilityLabel(locale.text(column.title) + " " + value)
                    if let subtitle = column.subtitle?(row, locale) {
                        Text(subtitle).font(.system(size: 11)).foregroundStyle(TDColor.secondary)
                    }
                }.padding(.leading, first ? (isFocal != nil ? 8 : 0) : 8)
                    .frame(width: column.width * scale, alignment: alignment(column))
                    .help(value)
            }
        }
        .frame(height: sessions ? 54 : 41)
        .overlay(alignment: .leading) {
            if focal {
                Capsule().fill(TDColor.accent).frame(width: 2.5, height: 22)
            }
        }
    }
}
