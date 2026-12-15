import SwiftUI
import TokenDeckCore

struct SessionsView: View {
    let s: DashboardSnapshot
    @Bindable var store: AppStore
    @Environment(\.locale) private var locale
    @FocusState private var focused: Bool
    private var costs: Bool { store.costs(s) }

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Segments(
                    options: [(false, "By Session"), (true, "By Project")], selection: $store.showProjects,
                    title: "Sessions & Projects")
                Spacer()
                Image(systemName: "magnifyingglass").foregroundStyle(TDColor.sub)
                TextField(locale.text("Search activity"), text: $store.sessionSearchText)
                    .textFieldStyle(.roundedBorder).focused($focused).frame(maxWidth: 280)
                if store.sessionSearchText.isEmpty {
                    Text(verbatim: "⌘F").font(.caption).foregroundStyle(TDColor.sub)
                } else {
                    Button(locale.text("Clear search"), systemImage: "xmark.circle.fill") {
                        store.sessionSearchText = ""
                    }.buttonStyle(.plain).labelStyle(.iconOnly)
                }
            }
            ScrollView {
                LazyVStack(spacing: 13) {
                    HStack {
                        sort(store.showProjects ? "Project" : "Session ID", \.record.name)
                        Text(verbatim: "/")
                        sort("Model", \.model)
                        Spacer()
                        sort("Agent", \.record.agent).frame(width: 105)
                        sort("Last active", \.record.lastActive).frame(width: 126, alignment: .trailing)
                        sort("Tokens", \.record.usage.totalTokens).frame(width: 90, alignment: .trailing)
                        if costs { sort("Cost", \.cost).frame(width: 104, alignment: .trailing) }
                        Color.clear.frame(width: 12, height: 1)
                    }.font(.callout.weight(.semibold))
                    if store.records.isEmpty {
                        EmptyState(
                            store.showProjects
                                ? "No matching projects" : "No matching sessions. Change your search or time range."
                        )
                    }
                    ForEach(store.records) { row in
                        Divider()
                        Button {
                            store.inspection = .record(row)
                        } label: {
                            RecordLine(row: row, costs: costs)
                        }.buttonStyle(.plain)
                    }
                }.panel().padding(.bottom, 22)
            }.scrollIndicators(.never).id(store.showProjects)
        }
        .onChange(of: store.searchFocus) { focused = true }
        .onAppear { if store.searchFocus > 0 { focused = true } }
        .onChange(of: costs, initial: true) {
            if !costs && store.sessionSort.first?.keyPath == \RecordRow.cost {
                store.sessionSort = [KeyPathComparator(\RecordRow.record.lastActive, order: .reverse)]
            }
        }
    }
    private func sort<T: Comparable>(_ title: String, _ key: KeyPath<RecordRow, T> & Sendable) -> some View {
        let current = store.sessionSort.first
        let active = current?.keyPath == key
        let ascending = current?.order == .forward
        return Button {
            store.sessionSort = [KeyPathComparator(key, order: active && !ascending ? .forward : .reverse)]
        } label: {
            HStack(spacing: 4) {
                Text(locale.text(title))
                if active { Image(systemName: ascending ? "chevron.up" : "chevron.down").font(.caption) }
            }
        }.buttonStyle(.plain).foregroundStyle(active ? TDColor.iris : TDColor.sub)
    }
}

private struct RecordLine: View {
    let row: RecordRow
    let costs: Bool
    @Environment(\.locale) private var locale
    var body: some View {
        let record = row.record
        HStack {
            VStack(alignment: .leading, spacing: 5) {
                Text(record.name).font(.body.monospaced().weight(.medium)).fixedSize(
                    horizontal: false, vertical: true)
                if !row.model.isEmpty {
                    Text(row.model + (record.models.count > 1 ? "  +\(record.models.count - 1)" : ""))
                        .font(.caption).foregroundStyle(TDColor.sub).fixedSize(horizontal: false, vertical: true)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            Text(DashboardProjector.agentName(record.agent)).font(.callout.weight(.medium))
                .foregroundStyle(TDColor.iris).padding(6).background(
                    TDColor.iris.opacity(0.1), in: .rect(cornerRadius: 7)
                )
                .frame(width: 105)
            VStack(alignment: .trailing) {
                Text(TDFormat.fullDate(record.lastActive, locale: locale))
                if record.path == nil {
                    Text(TDFormat.shortTime(record.lastActive, locale: locale)).font(.caption).foregroundStyle(
                        TDColor.sub)
                }
            }.frame(width: 126, alignment: .trailing)
            Text(TDFormat.tokens(record.usage.totalTokens)).frame(width: 90, alignment: .trailing)
            if costs { Text(locale.money(record.usage.cost)).bold().frame(width: 104, alignment: .trailing) }
            Image(systemName: "chevron.right").foregroundStyle(TDColor.sub).frame(width: 12)
        }.contentShape(.rect)
    }
}
