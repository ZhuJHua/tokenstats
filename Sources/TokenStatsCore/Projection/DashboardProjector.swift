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
        let isSingleDay = days == 1
        let isToday = isSingleDay && calendar.isDate(range.lowerBound, inSameDayAs: today)
        let priorDayBucket = daily[offset(-1, from: range.lowerBound)]
        let priorDayUsage = priorDayBucket?.usage
        let priorDayResolvedCost: Double? = visible ? priorDayBucket?.resolvedChartCost : nil
        let unfilteredDayResolvedCost: Double?
        if isSingleDay && visible {
            if filter.agent == nil {
                unfilteredDayResolvedCost = daily[range.lowerBound].map(\.resolvedChartCost) ?? 0
            } else if let fullRow = payload.unified.daily.first(where: { dates.period($0.period) == range.lowerBound }),
                      let fullBucket = bucket(fullRow, date: range.lowerBound, agent: nil, showCost: showCost)
            {
                unfilteredDayResolvedCost = fullBucket.resolvedChartCost
            } else {
                unfilteredDayResolvedCost = 0
            }
        } else {
            unfilteredDayResolvedCost = nil
        }
        let contextStart = offset(-6, from: last)
        let contextEnd = offset(1, from: last)
        let contextRange = contextStart..<contextEnd
        formatter.dateFormat = "yyyy-MM-dd"
        let contextBuckets = (-6...0).map { step -> UsageBucket in
            let day = offset(step, from: last)
            if let item = daily[day] { return item }
            return UsageBucket(
                date: day, period: formatter.string(from: day), usage: .init(), byAgent: [:],
                agentLabel: "", models: [], provenance: .calculated, agentCount: 0)
        }
        let activeContext = contextBuckets.filter { $0.usage.totalTokens > 0 }
        let contextTokens = contextBuckets.reduce(0) { $0 + $1.usage.totalTokens }
        let context7dAvgTokens: Double? = contextTokens > 0 ? Double(contextTokens) / 7.0 : nil
        let context7dAvgCost: Double?
        if visible, !activeContext.isEmpty, activeContext.contains(where: { $0.resolvedChartCost != nil }) {
            context7dAvgCost = contextBuckets.compactMap(\.resolvedChartCost).reduce(0, +) / 7.0
        } else {
            context7dAvgCost = nil
        }
        let agentBreakdown = buildAgentBreakdown(from: selected, visible: visible)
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
        let sessionResult = sessions(payload.unified.session, range, filter, showCost, &dates)
        let overviewProjects = projects(payload.instances, range, filter, showCost, ignoreSearch: true, &dates)
        let filteredProjects: [UsageRecord]
        if let q = filter.sessionSearch, !q.isEmpty {
            filteredProjects = overviewProjects.filter { project in
                ([project.path ?? "", project.id, "Claude Code"] + project.models)
                    .contains { $0.localizedCaseInsensitiveContains(q) }
            }
        } else {
            filteredProjects = overviewProjects
        }
        return .init(range: range, rangeLabel: label, availableAgents: agents, costVisible: visible,
                     isSingleDay: isSingleDay, isToday: isToday,
                     totals: sum, priorDayUsage: priorDayUsage, priorDayResolvedCost: priorDayResolvedCost,
                     unfilteredDayResolvedCost: unfilteredDayResolvedCost,
                     costDeltaPercent: delta(sum.cost, prior.cost), tokenDeltaPercent: delta(Double(sum.totalTokens), Double(prior.totalTokens)),
                     costSparkline: selected.compactMap(\.usage.cost), estimatedCacheSavings: savings, activeAgentCount: activeAgents.count,
                     activeDays: activeDays, peakDayCost: peakDayCost, peakDayTokens: peakDayTokens, dailyAvgTokens: dailyAvgTokens,
                     contextRange: contextRange, contextBuckets: contextBuckets, context7dAvgCost: context7dAvgCost, context7dAvgTokens: context7dAvgTokens,
                     agentBreakdown: agentBreakdown, activeSessionCount: sessionResult.activeCount, latestActivity: sessionResult.latestActivity,
                     overviewBuckets: overview, ledger: ledger, trend: trend,
                     trendAverage: trend.isEmpty ? nil : trend.reduce(0) { $0 + $1.value } / Double(max(1, averageDays)), dailyBudget: visible ? filter.dailyBudget : nil,
                     models: models, donut: donut, heatmap: CalendarHeatmapBuilder.build(daily: daily, now: now, calendar: calendar),
                     sessions: sessionResult.records, projects: filteredProjects, overviewProjects: overviewProjects,
                     popover: .init(today: daily[today]?.usage ?? .init(), last7d: total(bars), last30d: total(chronological.filter { (monthStart..<tomorrow).contains($0.date) }),
                                    dailyBars: bars, topModels: Array(models.prefix(4))))
    }

    public static func inspectPeriod(
        payload: RawUsagePayload, bucketDate: Date, unit: Granularity,
        filter: DashboardFilter, clipRange: Range<Date>? = nil, agentOverride: String? = nil,
        now: Date = .now, calendar: Calendar = calendar()
    ) -> PeriodInspection? {
        guard let interval = calendar.dateInterval(of: unit.component, for: bucketDate) else { return nil }
        var dates = ReportDates(calendar)
        let periodRange: Range<Date>
        if !payload.unified.daily.isEmpty, let clipRange {
            let lower = max(interval.start, clipRange.lowerBound)
            let upper = min(interval.end, clipRange.upperBound)
            guard lower < upper else { return nil }
            periodRange = lower..<upper
        } else {
            periodRange = interval.start..<interval.end
        }
        let showCost = filter.costMode != .hide && payload.options.costMode != .hide
        let effectiveAgent = agentOverride ?? filter.agent

        var dailyBuckets: [Date: UsageBucket] = [:]
        var matchedBuckets: [UsageBucket] = []
        var accumulator = ModelAccumulator()

        if !payload.unified.daily.isEmpty {
            for row in payload.unified.daily {
                guard let day = dates.period(row.period),
                      let item = bucket(row, date: day, agent: effectiveAgent, showCost: showCost)
                else { continue }
                dailyBuckets[day] = item
                if periodRange.contains(day) {
                    matchedBuckets.append(item)
                    let f = fields(row, agent: effectiveAgent)
                    accumulator.add(f?.modelBreakdowns ?? [], showCost: showCost)
                }
            }
        } else if unit == .weekly || unit == .monthly {
            let rows = unit == .weekly ? payload.unified.weekly : payload.unified.monthly
            for row in rows {
                guard let date = dates.period(row.period),
                      unit.periodStart(date, calendar: calendar) == interval.start,
                      let item = bucket(row, date: date, agent: effectiveAgent, showCost: showCost)
                else { continue }
                matchedBuckets.append(item)
                let f = fields(row, agent: effectiveAgent)
                accumulator.add(f?.modelBreakdowns ?? [], showCost: showCost)
            }
        }

        let usage = matchedBuckets.reduce(into: UsageAmount()) { $0.add($1.usage) }
        let visible = showCost && (usage.cost != nil || payload.unified.totals.totalCost != nil)
        let models = accumulator.ranked(byCost: visible)
        let byAgent = buildAgentBreakdown(from: matchedBuckets, visible: visible)

        let activeBuckets = matchedBuckets.filter { $0.usage.totalTokens > 0 }
        let isUnpriced = (!models.isEmpty && models.allSatisfy(\.isFullyUnpriced) && (usage.cost ?? 0) <= 0)
            || (!activeBuckets.isEmpty && activeBuckets.allSatisfy { $0.resolvedChartCost == nil })
        let resolvedCost: Double?
        if !visible || isUnpriced {
            resolvedCost = nil
        } else if usage.totalTokens == 0 {
            resolvedCost = 0
        } else {
            resolvedCost = usage.cost
        }

        var activeSessionCount = 0
        var latestActivity: Date?
        for row in payload.unified.session {
            guard effectiveAgent == nil || row.agent == effectiveAgent,
                  let instant = dates.instant(row.metadata?.lastActivity),
                  periodRange.contains(instant)
            else { continue }
            activeSessionCount += 1
            if latestActivity.map({ instant > $0 }) ?? true { latestActivity = instant }
        }

        let inputSide = usage.input + usage.cacheWrite + usage.cacheRead
        let savings: Double? = visible && !isUnpriced && inputSide > 0
            ? usage.cost.map { $0 / Double(inputSide) * Double(usage.cacheRead) * 0.9 }
            : nil

        var vs7dAveragePercent: Double?
        if unit == .daily, usage.totalTokens > 0, !dailyBuckets.isEmpty {
            let contextDays = (-6...0).compactMap { step -> UsageBucket? in
                guard let day = calendar.date(byAdding: .day, value: step, to: interval.start) else { return nil }
                return dailyBuckets[day]
            }
            let activeContext = contextDays.filter { $0.usage.totalTokens > 0 }
            if visible {
                if let dayCost = resolvedCost, !activeContext.isEmpty,
                   activeContext.contains(where: { $0.resolvedChartCost != nil }) {
                    let avgCost = contextDays.compactMap(\.resolvedChartCost).reduce(0, +) / 7.0
                    if avgCost > 0 {
                        vs7dAveragePercent = 100 * (dayCost - avgCost) / avgCost
                    }
                }
            } else {
                let sumTokens = contextDays.reduce(0) { $0 + $1.usage.totalTokens }
                if sumTokens > 0 {
                    let avgTokens = Double(sumTokens) / 7.0
                    vs7dAveragePercent = 100 * (Double(usage.totalTokens) - avgTokens) / avgTokens
                }
            }
        }

        return PeriodInspection(
            date: interval.start, unit: unit, range: periodRange, clipRange: clipRange, agent: agentOverride,
            usage: usage, resolvedCost: resolvedCost,
            byAgent: byAgent, models: models, activeSessionCount: activeSessionCount,
            latestActivity: latestActivity, estimatedCacheSavings: savings,
            vs7dAveragePercent: vs7dAveragePercent)
    }

    private static func buildAgentBreakdown(
        from buckets: [UsageBucket], visible: Bool
    ) -> [AgentUsageSummary] {
        var sums: [String: UsageAmount] = [:]
        for bucket in buckets {
            for (id, amount) in bucket.byAgent where amount.totalTokens > 0 || (amount.cost ?? 0) > 0 {
                sums[id, default: .init()].add(amount)
            }
        }
        let ordered = sums.sorted { $0.key < $1.key }
        let totalTokens = ordered.reduce(0) { $0 + $1.value.totalTokens }
        let totalCost: Double? = visible ? ordered.compactMap(\.value.cost).reduce(0, +) : nil
        return ordered.map { id, usage in
            let tokenShare = totalTokens > 0 ? Double(usage.totalTokens) / Double(totalTokens) : 0
            let resolvedCost: Double? = visible ? usage.cost : nil
            let costShare: Double? = if let totalCost, totalCost > 0 {
                resolvedCost.map { $0 / totalCost }
            } else {
                nil
            }
            return AgentUsageSummary(
                id: id, displayName: agentName(id), usage: usage, resolvedCost: resolvedCost,
                tokenShare: tokenShare, costShare: costShare)
        }.sorted {
            $0.usage.totalTokens == $1.usage.totalTokens
                ? $0.id < $1.id
                : $0.usage.totalTokens > $1.usage.totalTokens
        }
    }

    fileprivate static func donutSlices(for models: [ModelSummary]) -> [ModelSummary] {
        var donut = Array(models.prefix(6))
        if models.count > 6 {
            var other = ModelSummary(name: "Other", colorIndex: 6)
            for model in models.dropFirst(6) {
                other.usage.add(model.usage)
                other.hasPricedUsage = other.hasPricedUsage || model.hasPricedUsage
                other.hasUnpricedUsage = other.hasUnpricedUsage || model.hasUnpricedUsage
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
    private static func sliceIsFullyUnpriced(_ slice: CCUsageAgentSlice) -> Bool {
        guard slice.totalTokens > 0 else { return false }
        if slice.totalCost == nil { return true }
        if !slice.modelBreakdowns.isEmpty,
           slice.modelBreakdowns.allSatisfy({ $0.provenance == .unpriced && ($0.cost ?? 0) <= 0 }),
           (slice.totalCost ?? 0) <= 0
        {
            return true
        }
        return false
    }
    private static func bucket(_ row: CCUsagePeriodRow, date: Date, agent: String?, showCost: Bool) -> UsageBucket? {
        guard let fields = fields(row, agent: agent) else { return nil }
        var byAgent: [String: UsageAmount] = [:]
        for slice in row.agents where agent == nil || agent == slice.agent {
            var amount = slice.amount(showCost: showCost)
            if showCost && sliceIsFullyUnpriced(slice) { amount.cost = nil }
            byAgent[slice.agent] = amount
        }
        let ids = agent.map { [$0] } ?? (byAgent.isEmpty ? row.metadata?.agents ?? [] : Array(byAgent.keys))
        return .init(date: date, period: row.period, usage: fields.amount(showCost: showCost), byAgent: byAgent,
                     agentLabel: ids.count == 1 ? agentName(ids[0]) : "\(ids.count) agents", models: fields.modelsUsed,
                     provenance: fields.modelBreakdowns.map(\.provenance).max { $0.rawValue < $1.rawValue } ?? .calculated, agentCount: ids.count)
    }
}

extension DashboardSnapshot {
    /// Reuse the projected shares while changing the order and the membership of the tail slice.
    package func modelDistribution(byCost: Bool) -> (ranked: [ModelSummary], donut: [ModelSummary]) {
        var ranked = models.sorted { $0.ranksBefore($1, byCost: byCost) }
        for index in ranked.indices { ranked[index].colorIndex = index }
        return (ranked, DashboardProjector.donutSlices(for: ranked))
    }
}
