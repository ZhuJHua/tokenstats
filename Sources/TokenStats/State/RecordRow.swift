import SwiftUI
import TokenStatsCore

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
