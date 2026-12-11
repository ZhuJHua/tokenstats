import Foundation

extension DashboardProjector {
    static func sessions(_ rows: [CCUsageSessionRow], _ range: Range<Date>, _ filter: DashboardFilter,
                         _ showCost: Bool, _ dates: inout ReportDates) -> [UsageRecord] {
        let query = filter.sessionSearch?.lowercased() ?? ""
        let records: [UsageRecord] = rows.compactMap { row in
            guard filter.agent == nil || row.agent == filter.agent,
                  let date = dates.instant(row.metadata?.lastActivity), range.contains(date) else { return nil }
            if !query.isEmpty && !([row.period, row.agent, agentName(row.agent)] + row.modelsUsed).contains(where: { $0.lowercased().contains(query) }) { return nil }
            var mix = ModelAccumulator()
            mix.add(row.modelBreakdowns, showCost: showCost)
            return .init(id: row.period, name: row.period, agent: row.agent, path: nil, firstActive: nil, lastActive: date,
                         daysActive: nil, usage: row.amount(showCost: showCost), models: row.modelsUsed, modelMix: mix.ranked(byCost: showCost))
        }
        return sorted(records, by: filter.sort)
    }
    static func projects(_ report: CCUsageInstancesReport?, _ range: Range<Date>, _ filter: DashboardFilter,
                         _ showCost: Bool, _ dates: inout ReportDates) -> [UsageRecord] {
        guard let report, filter.agent == nil || filter.agent == "claude" else { return [] }
        var result: [UsageRecord] = []
        for (id, rows) in report.projects {
            var days = Set<Date>(), names = Set<String>(), mix = ModelAccumulator(), sum = UsageAmount()
            for row in rows {
                guard let day = dates.period(row.date), range.contains(day) else { continue }
                days.insert(day)
                names.formUnion(row.modelsUsed)
                mix.add(row.modelBreakdowns, showCost: showCost)
                sum.add(row.amount(showCost: showCost))
            }
            guard let last = days.max() else { continue }
            // The slug encoding is lossy. Preserve hyphens in a repository name after Developer.
            let path: String
            if id.hasPrefix("-"), let marker = id.range(of: "-Developer-") {
                path = id[..<marker.lowerBound].replacingOccurrences(of: "-", with: "/") + "/Developer/" + id[marker.upperBound...]
            } else { path = id.hasPrefix("-") ? id.replacingOccurrences(of: "-", with: "/") : id }
            let models = names.sorted()
            if let q = filter.sessionSearch, !q.isEmpty, !([path, id, "Claude Code"] + models).contains(where: { $0.localizedCaseInsensitiveContains(q) }) { continue }
            result.append(.init(id: id, name: URL(fileURLWithPath: path).lastPathComponent, agent: "claude", path: path,
                                firstActive: days.min(), lastActive: last, daysActive: days.count, usage: sum, models: models,
                                modelMix: mix.ranked(byCost: showCost)))
        }
        return sorted(result, by: filter.sort)
    }
    static func sorted(_ rows: [UsageRecord], by order: UsageSort) -> [UsageRecord] {
        rows.sorted { a, b in
            switch order {
            case .tokens where a.usage.totalTokens != b.usage.totalTokens: return a.usage.totalTokens > b.usage.totalTokens
            case .cost where a.usage.cost != b.usage.cost: return (a.usage.cost ?? -.infinity) > (b.usage.cost ?? -.infinity)
            case .lastActive where a.lastActive != b.lastActive: return a.lastActive > b.lastActive
            case .name where a.name != b.name: return a.name < b.name
            default: return a.id == b.id ? a.agent < b.agent : a.id < b.id
            }
        }
    }
    static func blockSummaries(_ payload: RawUsagePayload, filter: DashboardFilter, showCost: Bool,
                               now: Date, dates: inout ReportDates) -> [BlockSummary] {
        guard filter.agent == nil || filter.agent == "claude", let blocks = payload.blocks?.blocks else { return [] }
        let fallback: Int?
        switch payload.options.tokenLimit {
        case .max: fallback = blocks.lazy.filter { !$0.isActive && !$0.isGap }.map(\.totalTokens).max()
        case .fixed(let n): fallback = n
        }
        return blocks.compactMap { block in
            guard let start = dates.instant(block.startTime), let end = dates.instant(block.endTime) else { return nil }
            let limit = block.tokenLimitStatus?.limit ?? fallback
            let status: CCUsageLimitState?
            if let supplied = block.tokenLimitStatus { status = supplied.status }
            else if let limit, limit > 0, !block.isGap {
                if block.totalTokens > limit { status = .exceeds }
                else if (block.projection?.totalTokens ?? 0) > limit { status = .warning }
                else { status = .ok }
            } else { status = nil }
            let percent = limit.flatMap { $0 > 0 ? 100 * Double(block.totalTokens) / Double($0) : nil }
            return BlockSummary(id: block.id, start: start, end: end, isGap: block.isGap, isActive: block.isActive,
                                entries: block.entries, models: block.models, totalTokens: block.totalTokens, cost: showCost ? block.costUSD : nil,
                                limit: limit, percentOfLimit: block.tokenLimitStatus?.percentUsed ?? percent, status: status,
                                elapsedMinutes: max(0, Int(min(now, end).timeIntervalSince(start) / 60)),
                                remainingMinutes: max(0, Int(end.timeIntervalSince(max(now, start)) / 60)),
                                tokensPerMinute: block.burnRate?.tokensPerMinute, costPerHour: showCost ? block.burnRate?.costPerHour : nil,
                                projectedTokens: block.projection?.totalTokens ?? block.tokenLimitStatus?.projectedUsage, projectedCost: showCost ? block.projection?.totalCost : nil)
        }.sorted { $0.start > $1.start }
    }
}
