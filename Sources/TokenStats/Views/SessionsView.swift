import SwiftUI
import TokenStatsCore

extension RecordRow {
    fileprivate var days: Int { record.daysActive ?? 0 }
    fileprivate var agentName: String { DashboardProjector.agentName(record.agent) }
}

struct SessionsView: View {
    let s: DashboardSnapshot
    @Bindable var store: AppStore
    @Environment(\.locale) private var locale
    @FocusState private var focused: Bool
    private var costs: Bool { store.costs(s) }

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Segments(
                    options: [(false, "By Session"), (true, "By Project")], selection: $store.showProjects,
                    title: "Sessions & Projects")
                Spacer()
                HStack(spacing: 4) {
                    ToolIcon.search.frame(width: 15, height: 15).accessibilityHidden(true)
                    TextField(locale.text("Search activity"), text: $store.sessionSearchText)
                        .textContentType(nil).autocorrectionDisabled(true)
                        .textFieldStyle(.plain).focused($focused).frame(width: 225).foregroundStyle(TDColor.ink)
                    if store.sessionSearchText.isEmpty {
                        Text(verbatim: "⌘F").font(.system(size: 12))
                    } else {
                        Button(locale.text("Clear search"), systemImage: "xmark.circle.fill") {
                            store.sessionSearchText = ""
                        }.buttonStyle(.plain).labelStyle(.iconOnly)
                    }
                }.foregroundStyle(TDColor.secondary).padding(.horizontal, 9).frame(height: 30)
                    .background(TDColor.canvas, in: .rect(cornerRadius: 9))
                    .overlay {
                        RoundedRectangle(cornerRadius: 9).strokeBorder(focused ? TDColor.accent : TDColor.border)
                    }
            }
            Ledger(
                rows: store.records, id: \.id, columns: columns, order: $store.recordOrder, sessions: true,
                empty: store.showProjects
                    ? "No matching projects" : "No matching sessions. Change your search or time range."
            ) {
                store.inspection = .record($0)
            }.id(store.showProjects)
        }.panel().padding(.bottom, 32)
            .onChange(of: store.searchFocus) { focused = true }
            .onAppear { if store.searchFocus > 0 { focused = true } }
            .onChange(of: costs, initial: true) {
                if !costs && store.recordOrder.keyPath == \RecordRow.cost {
                    store.recordOrder = KeyPathComparator(\RecordRow.record.lastActive, order: .reverse)
                }
            }
    }

    private var columns: [LedgerColumn<RecordRow>] {
        var columns: [LedgerColumn<RecordRow>] = []
        if store.showProjects {
            columns = [
                .init("Project", 225, \.record.name, subtitle: { row, _ in row.record.path }) { row, _ in
                    row.record.name
                },
                .init("Active days", 115, \.days) { row, _ in row.record.daysActive?.formatted() ?? "—" },
                .init("Last used", 135, \.record.lastActive) {
                    TDFormat.fullDate($0.record.lastActive, locale: $1)
                },
            ]
        } else {
            columns = [
                .init(
                    "Session", 184, \.record.name,
                    subtitle: {
                        $0.record.path ?? TDFormat.shortTime($0.record.lastActive, locale: $1)
                    }
                ) { row, _ in row.record.name },
                .init("Date", 115, \.record.lastActive) { TDFormat.fullDate($0.record.lastActive, locale: $1) },
                .init("Agent", 104, \.agentName) { row, _ in row.agentName },
                .init("Model", 147, \.model) { row, locale in
                    let extra = row.record.models.count - 1
                    return L10n.modelDisplayName(row.model, locale: locale) + (extra > 0 ? " +\(extra)" : "")
                },
            ]
        }
        columns += [
            .init("Cache hit", 94, \.record.usage.cacheHitPercent) { row, _ in
                TDFormat.percent(row.record.usage.cacheHitPercent)
            },
            .init("Tokens", 90, \.record.usage.totalTokens) { row, _ in
                TDFormat.tokens(row.record.usage.totalTokens)
            },
        ]
        if costs { columns.append(.init("Cost", 100, \.cost) { $1.money($0.record.usage.cost) }) }
        return columns
    }
}
