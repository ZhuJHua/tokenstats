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
    @Environment(\.locale) private var locale
    let s: DashboardSnapshot
    @Bindable var store: AppStore
    @FocusState private var focused: Bool
    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Segments(
                    options: [(false, "By Session"), (true, "By Project")], selection: $store.showProjects,
                    title: "Sessions & Projects")
                Spacer()
                TextField(locale.text("Search sessions"), text: $store.sessionSearchText).textFieldStyle(
                    .roundedBorder
                ).focused($focused).frame(maxWidth: 245)
            }.padding(.horizontal, 32)
            if store.records.isEmpty {
                EmptyState("No matching sessions. Change your search or time range.").dashboardCard()
            } else {
                records
            }
        }.onChange(of: store.searchFocus) { focused = true }.onAppear {
            if store.searchFocus > 0 { focused = true }
        }
    }
    private var records: some View {
        Table(
            store.records,
            selection: $store.selectedRecordID, sortOrder: $store.sessionSort
        ) {
            TableColumn(locale.text(store.showProjects ? "Project" : "Session ID"), value: \.record.name) { r in
                VStack(alignment: .leading) {
                    Text(r.record.name).font(.caption.bold())
                    Text(r.record.id).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }.lineLimit(1).help(r.record.id)
            }.width(min: 130, ideal: 210)
            TableColumn(locale.text("Agent"), value: \.record.agent) {
                Tag(DashboardProjector.agentName($0.record.agent))
            }
            TableColumn(locale.text("Model"), value: \.model) { r in
                Tag(r.model + (r.record.models.count > 1 ? " +\(r.record.models.count-1)" : "")).help(
                    r.record.models.joined(separator: "\n"))
            }
            TableColumn(locale.text("Last active"), value: \.record.lastActive) { r in
                VStack(alignment: .trailing) {
                    Text(TDFormat.fullDate(r.record.lastActive, locale: locale))
                    Text(TDFormat.shortTime(r.record.lastActive, locale: locale))
                }.font(.caption.monospacedDigit())
            }
            TableColumn(locale.text("Total tokens"), value: \.record.usage.totalTokens) {
                CountCell($0.record.usage.totalTokens)
            }
            TableColumn(locale.text("Cost"), value: \.cost) {
                Text(s.costVisible ? locale.money($0.record.usage.cost) : locale.text("Hidden")).font(
                    .caption.monospacedDigit())
            }
        }.tableStyle(.inset(alternatesRowBackgrounds: false)).scrollIndicators(.never).frame(
            minHeight: 400, maxHeight: .infinity)
    }
}
