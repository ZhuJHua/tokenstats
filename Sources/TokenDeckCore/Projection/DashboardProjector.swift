import Foundation

public enum DashboardProjector {
    public static func calendar(timeZone: TimeZone = .current, firstWeekday: Int = 2) -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        cal.firstWeekday = firstWeekday
        cal.locale = Locale(identifier: "en_US_POSIX")
        return cal
    }
    public static func agentName(_ id: String) -> String {
        ["claude": "Claude Code", "codex": "Codex", "antigravity": "Antigravity", "gemini": "Gemini CLI",
         "opencode": "OpenCode", "copilot": "Copilot CLI"][id] ?? id.capitalized
    }
    public static func project(payload: RawUsagePayload, filter: DashboardFilter, now: Date,
                               calendar: Calendar = calendar()) -> DashboardSnapshot {
        var dates = ReportDates(calendar)
        let today = calendar.startOfDay(for: now)
        func offset(_ n: Int, from date: Date) -> Date { calendar.date(byAdding: .day, value: n, to: date)! }
        let tomorrow = offset(1, from: today)
        let showCost = filter.costMode != .hide && payload.options.costMode != .hide
        var agentTokens: [String: Int] = [:]
        var dayRows: [(Date, CCUsagePeriodRow)] = []
        var daily: [Date: UsageBucket] = [:]
        var agentIDsByDay: [Date: [String]] = [:]
        var earliest = today
        for row in payload.unified.daily {
            for id in row.metadata?.agents ?? [] { agentTokens[id, default: 0] += 0 }
            for slice in row.agents { agentTokens[slice.agent, default: 0] += slice.totalTokens }
            guard let day = dates.period(row.period) else { continue }
            earliest = min(earliest, day)
            if let item = bucket(row, date: day, agent: filter.agent, showCost: showCost) {
                daily[day] = item
                agentIDsByDay[day] = filter.agent.map { [$0] } ?? row.metadata?.agents ?? Array(item.byAgent.keys)
                dayRows.append((day, row))
            }
        }
        var sessionTokens: [String: Int] = [:]
        for row in payload.unified.session {
            sessionTokens[row.agent, default: 0] += row.totalTokens
            if filter.timeRange == .allTime, let date = dates.instant(row.metadata?.lastActivity) { earliest = min(earliest, date) }
        }
        // The supplied sections may cover different periods. Discover additional agents
        // without counting the same usage twice across daily, weekly and monthly rows.
        for section in [payload.unified.weekly, payload.unified.monthly] {
            var sectionTokens: [String: Int] = [:]
            for row in section {
                if filter.timeRange == .allTime, payload.unified.daily.isEmpty, let date = dates.period(row.period) {
                    earliest = min(earliest, date)
                }
                for slice in row.agents { sectionTokens[slice.agent, default: 0] += slice.totalTokens }
                for id in row.metadata?.agents ?? [] { sectionTokens[id, default: 0] += 0 }
            }
            for (id, count) in sectionTokens where (agentTokens[id] ?? 0) == 0 { agentTokens[id] = count }
        }
        for (id, count) in sessionTokens where (agentTokens[id] ?? 0) == 0 { agentTokens[id] = count }
        if filter.timeRange == .allTime {
            for rows in payload.instances?.projects.values ?? [:].values {
                for row in rows { if let day = dates.period(row.date) { earliest = min(earliest, day) } }
            }
        }
        let range: Range<Date>
        switch filter.timeRange {
        case .today: range = today..<tomorrow
        case .last7d: range = offset(-6, from: today)..<tomorrow
        case .last30d: range = offset(-29, from: today)..<tomorrow
        case .thisMonth: range = calendar.dateInterval(of: .month, for: today)!.start..<tomorrow
        case .allTime: range = calendar.startOfDay(for: earliest)..<tomorrow
        case .custom(let start, let end):
            let lower = calendar.startOfDay(for: start)
            range = lower..<max(lower, calendar.startOfDay(for: end))
        }
        let days = calendar.dateComponents([.day], from: range.lowerBound, to: range.upperBound).day ?? 0
        let previous = offset(-days, from: range.lowerBound)..<range.lowerBound
        let chronological = daily.values.sorted { $0.date < $1.date }
        let selected = chronological.filter { range.contains($0.date) }
        func total(_ values: [UsageBucket]) -> UsageAmount { values.reduce(into: .init()) { $0.add($1.usage) } }
        let sum = total(selected), prior = total(chronological.filter { previous.contains($0.date) })
        func delta(_ value: Double?, _ baseline: Double?) -> Double? {
            guard let value, let baseline, baseline > 0 else { return nil }
            return 100 * (value - baseline) / baseline
        }
        var accumulator = ModelAccumulator()
        for (day, row) in dayRows where range.contains(day) {
            let fields = fields(row, agent: filter.agent)
            accumulator.add(fields?.modelBreakdowns ?? [], showCost: showCost)
        }
        let visible = showCost && (sum.cost != nil || payload.unified.totals.totalCost != nil)
        let models = accumulator.ranked(byCost: visible)
        let donut = donutSlices(for: models)
        func buckets(_ unit: Granularity) -> [UsageBucket] {
            if unit == .daily { return selected }
            if !payload.unified.daily.isEmpty {
                let component: Calendar.Component = unit == .weekly ? .weekOfYear : .month
                let groups = Dictionary(grouping: selected) { calendar.dateInterval(of: component, for: $0.date)!.start }
                let label = DateFormatter()
                label.locale = Locale(identifier: "en_US_POSIX")
                label.calendar = calendar
                label.timeZone = calendar.timeZone
                label.dateFormat = unit == .weekly ? "yyyy-MM-dd" : "yyyy-MM"
                return groups.map { start, days in
                    var byAgent: [String: UsageAmount] = [:], ids = Set<String>(), models = Set<String>()
                    var usage = UsageAmount(), provenance = PricingProvenance.calculated
                    for day in days {
                        usage.add(day.usage)
                        for (id, amount) in day.byAgent { byAgent[id, default: .init()].add(amount) }
                        ids.formUnion(day.byAgent.keys)
                        ids.formUnion(agentIDsByDay[day.date] ?? [])
                        models.formUnion(day.models)
                        if day.provenance.rawValue > provenance.rawValue { provenance = day.provenance }
                    }
                    let agents = ids.count == 1 ? agentName(ids.first!) : "\(ids.count) agents"
                    return UsageBucket(date: start, period: label.string(from: start), usage: usage, byAgent: byAgent,
                                       agentLabel: agents, models: models.sorted(), provenance: provenance, agentCount: ids.count)
                }.sorted { $0.date < $1.date }
            }
            let rows = unit == .weekly ? payload.unified.weekly : payload.unified.monthly
            return rows.compactMap { row in
                guard let date = dates.period(row.period), date < range.upperBound,
                      let end = calendar.date(byAdding: unit == .weekly ? .day : .month, value: unit == .weekly ? 7 : 1, to: date),
                      end > range.lowerBound else { return nil }
                return bucket(row, date: date, agent: filter.agent, showCost: showCost)
            }.sorted { $0.date < $1.date }
        }
        let ledger = buckets(filter.granularity)
        let overview = days <= 90 ? selected : filter.granularity == .weekly ? ledger : buckets(.weekly)
        let trend = selected.compactMap { row -> TrendPoint? in
            (visible ? row.usage.cost : Double(row.usage.totalTokens)).map { .init(date: row.date, value: $0, totalTokens: row.usage.totalTokens) }
        }
        let averageStart = filter.timeRange == .allTime ? selected.first?.date ?? range.lowerBound : range.lowerBound
        let averageDays = calendar.dateComponents([.day], from: averageStart, to: range.upperBound).day ?? days
        let activeSelection = selected.filter { $0.usage.totalTokens > 0 }
        let activeDays = activeSelection.count
        let peakDayCost = visible ? activeSelection.compactMap(\.usage.cost).max() : nil
        let peakDayTokens = activeSelection.map(\.usage.totalTokens).max()
        let dailyAvgTokens = selected.isEmpty ? nil : Double(sum.totalTokens) / Double(max(1, averageDays))
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        let last = days == 0 ? range.lowerBound : offset(-1, from: range.upperBound)
        let sameYear = calendar.component(.year, from: last) == calendar.component(.year, from: range.lowerBound)
        formatter.dateFormat = sameYear ? "MMM d" : "MMM d, yyyy"
        let firstLabel = formatter.string(from: range.lowerBound)
        formatter.dateFormat = "MMM d, yyyy"
        let label = (days > 1 ? firstLabel + " – " : "") + formatter.string(from: last)
        let bars = (-6...0).map { step in
            let day = offset(step, from: today)
            let item = daily[day]
            let weekday = calendar.shortWeekdaySymbols[calendar.component(.weekday, from: day) - 1]
            return UsageBucket(date: day, period: weekday, usage: item?.usage ?? .init(), byAgent: item?.byAgent ?? [:],
                               agentLabel: item?.agentLabel ?? "", models: item?.models ?? [], provenance: item?.provenance ?? .calculated, agentCount: item?.agentCount ?? 0)
        }
        let agents = agentTokens.map { AgentSummary(id: $0.key, displayName: agentName($0.key), tokens: $0.value) }
            .sorted { $0.tokens == $1.tokens ? $0.id < $1.id : $0.tokens > $1.tokens }
        var activeAgents = Set(selected.flatMap { $0.byAgent.filter { $0.value.totalTokens > 0 }.keys })
        if filter.agent == nil {
            for (date, row) in dayRows where row.agents.isEmpty && row.totalTokens > 0 && range.contains(date) {
                activeAgents.formUnion(row.metadata?.agents ?? [])
            }
        }
        // Approximate the blended input price with observed spend per input-side token.
        // A cache read is assumed to save 90% of that price. Output pricing is unavailable separately.
        let inputSide = sum.input + sum.cacheWrite + sum.cacheRead
        let savings = inputSide > 0 ? sum.cost.map { $0 / Double(inputSide) * Double(sum.cacheRead) * 0.9 } : nil
        let monthStart = offset(-29, from: today)
        return .init(range: range, rangeLabel: label, availableAgents: agents, costVisible: visible, totals: sum,
                     costDeltaPercent: delta(sum.cost, prior.cost), tokenDeltaPercent: delta(Double(sum.totalTokens), Double(prior.totalTokens)),
                     costSparkline: selected.compactMap(\.usage.cost), estimatedCacheSavings: savings, activeAgentCount: activeAgents.count,
                     activeDays: activeDays, peakDayCost: peakDayCost, peakDayTokens: peakDayTokens, dailyAvgTokens: dailyAvgTokens,
                     overviewBuckets: overview, ledger: ledger, trend: trend,
                     trendAverage: trend.isEmpty ? nil : trend.reduce(0) { $0 + $1.value } / Double(max(1, averageDays)), dailyBudget: visible ? filter.dailyBudget : nil,
                     models: models, donut: donut, heatmap: CalendarHeatmapBuilder.build(daily: daily, now: now, calendar: calendar),
                     sessions: sessions(payload.unified.session, range, filter, showCost, &dates), projects: projects(payload.instances, range, filter, showCost, &dates),
                     popover: .init(today: daily[today]?.usage ?? .init(), last7d: total(bars), last30d: total(chronological.filter { (monthStart..<tomorrow).contains($0.date) }),
                                    dailyBars: bars, topModels: Array(models.prefix(4))))
    }

    fileprivate static func donutSlices(for models: [ModelSummary]) -> [ModelSummary] {
        var donut = Array(models.prefix(6))
        if models.count > 6 {
            var other = ModelSummary(name: "Other", colorIndex: 6)
            for model in models.dropFirst(6) {
                other.usage.add(model.usage)
                other.tokenShare += model.tokenShare
                if let fraction = model.costShare { other.costShare = (other.costShare ?? 0) + fraction }
            }
            donut.append(other)
        }
        return donut
    }

    private static func fields(_ row: CCUsagePeriodRow, agent: String?) -> (any UsageFields)? {
        guard let agent else { return row }
        return row.agents.first { $0.agent == agent }
    }
    private static func bucket(_ row: CCUsagePeriodRow, date: Date, agent: String?, showCost: Bool) -> UsageBucket? {
        guard let fields = fields(row, agent: agent) else { return nil }
        var byAgent: [String: UsageAmount] = [:]
        for slice in row.agents where agent == nil || agent == slice.agent { byAgent[slice.agent] = slice.amount(showCost: showCost) }
        let ids = agent.map { [$0] } ?? (byAgent.isEmpty ? row.metadata?.agents ?? [] : Array(byAgent.keys))
        return .init(date: date, period: row.period, usage: fields.amount(showCost: showCost), byAgent: byAgent,
                     agentLabel: ids.count == 1 ? agentName(ids[0]) : "\(ids.count) agents", models: fields.modelsUsed,
                     provenance: fields.modelBreakdowns.map(\.provenance).max { $0.rawValue < $1.rawValue } ?? .calculated, agentCount: ids.count)
    }
}

extension DashboardSnapshot {
    /// Reuse the projected shares while changing the order and the membership of the tail slice.
    package func modelDistribution(byCost: Bool) -> (ranked: [ModelSummary], donut: [ModelSummary]) {
        if byCost { return (models, donut) }
        var ranked = models.sorted { lhs, rhs in
            if lhs.usage.totalTokens == rhs.usage.totalTokens { return lhs.name < rhs.name }
            return lhs.usage.totalTokens > rhs.usage.totalTokens
        }
        for index in ranked.indices { ranked[index].colorIndex = index }
        return (ranked, DashboardProjector.donutSlices(for: ranked))
    }
}
