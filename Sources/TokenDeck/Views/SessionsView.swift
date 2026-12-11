import SwiftUI
import TokenDeckCore

struct RecordRow: Identifiable, Sendable {
    let record: UsageRecord
    struct ID: Hashable, Sendable {
        let agent: String, session: String, occurrence: Int
    }
    let id: ID
    static func rows(_ records: [UsageRecord]) -> [Self] {
        var occurrences: [String: [String: Int]] = [:]
        return records.map { record in
            let index = occurrences[record.agent]?[record.id] ?? 0
            occurrences[record.agent, default: [:]][record.id] = index + 1
            return Self(record: record, id: ID(agent: record.agent, session: record.id, occurrence: index))
        }
    }
    var cost: Double { record.usage.cost ?? -1 }
    var model: String { record.models.first ?? "" }
}
struct SessionsView: View {
    let s: DashboardSnapshot
    @Bindable var store: AppStore
    @FocusState private var focused: Bool
    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Segments(
                    options: [(false, "By Session"), (true, "By Project")], selection: $store.showProjects)
                Spacer()
                HStack {
                    Image(systemName: "magnifyingglass")
                    TextField(
                        "Search sessions",
                        text: Binding(
                            get: { store.filter.sessionSearch ?? "" },
                            set: { store.filter.sessionSearch = $0 })
                    ).textFieldStyle(.plain).focused($focused)
                    Text("⌘F").numeric(10)
                }.padding(6).frame(maxWidth: 245).background(
                    TDColor.controlSurface, in: RoundedRectangle(cornerRadius: 6))
            }
            if store.records.isEmpty {
                EmptyState("No matching sessions. Change your search or time range.").card()
            } else {
                records.card(0)
            }
        }.onChange(of: store.searchFocus) { focused = true }.onAppear {
            if store.searchFocus > 0 { focused = true }
        }
    }
    private var records: some View {
        Table(
            store.records,
            selection: Binding(
                get: { if case .record(let r) = store.inspection { r.id } else { nil } },
                set: { id in
                    if let r = store.records.first(where: { $0.id == id }) { store.inspection = .record(r) }
                }), sortOrder: $store.sessionSort
        ) {
            TableColumn(store.showProjects ? "Project" : "Session ID", value: \.record.name) { r in
                VStack(alignment: .leading) {
                    Text(r.record.name).font(.caption.bold())
                    Text(r.record.id).numeric(9).foregroundStyle(.secondary)
                }.lineLimit(1).help(r.record.id)
            }.width(min: 130, ideal: 210)
            TableColumn("Agent", value: \.record.agent) { Tag(DashboardProjector.agentName($0.record.agent)) }
            TableColumn("Models", value: \.model) { r in
                Tag(r.model + (r.record.models.count > 1 ? " +\(r.record.models.count-1)" : "")).help(
                    r.record.models.joined(separator: "\n"))
            }
            TableColumn("Last active", value: \.record.lastActive) { r in
                VStack(alignment: .trailing) {
                    Text(r.record.lastActive.formatted(date: .abbreviated, time: .omitted))
                    Text(r.record.lastActive.formatted(date: .omitted, time: .shortened))
                }.numeric(10)
            }
            TableColumn("Total tokens", value: \.record.usage.totalTokens) {
                CountCell($0.record.usage.totalTokens)
            }
            TableColumn("Cost", value: \.cost) {
                Text(s.costVisible ? money($0.record.usage.cost) : "Hidden").numeric()
            }
        }.frame(minHeight: 400, maxHeight: .infinity)
    }
}
