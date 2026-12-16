import Foundation

extension Granularity {
    package var component: Calendar.Component {
        switch self {
        case .daily: .day
        case .weekly: .weekOfYear
        case .monthly: .month
        }
    }

    package func periodStart(_ date: Date, calendar: Calendar) -> Date {
        calendar.dateInterval(of: component, for: date)?.start ?? date
    }
}

extension UsageBucket {
    /// Fill only chart gaps. The ledger and active-period counts stay sparse.
    package static func chartSeries(
        _ samples: [UsageBucket], domain: ClosedRange<Date>, unit: Granularity, calendar: Calendar,
        maxPeriods: Int = 750
    ) -> [UsageBucket] {
        guard !samples.isEmpty else { return [] }
        var byPeriod: [Date: UsageBucket] = [:]
        for sample in samples { byPeriod[unit.periodStart(sample.date, calendar: calendar)] = sample }
        var cursor = unit.periodStart(domain.lowerBound, calendar: calendar)
        var series: [UsageBucket] = []
        while cursor < domain.upperBound {
            guard series.count < maxPeriods else { return samples }
            series.append(byPeriod[cursor] ?? UsageBucket(
                date: cursor, period: "", usage: UsageAmount(cost: 0), byAgent: [:],
                agentLabel: "", models: [], provenance: .calculated, agentCount: 0))
            guard let next = calendar.dateInterval(of: unit.component, for: cursor)?.end, next > cursor else { break }
            cursor = next
        }
        return series
    }

    package var resolvedChartCost: Double? {
        if usage.totalTokens == 0 && usage.cost == nil { return 0 }
        if provenance == .unpriced && (usage.cost ?? 0) <= 0 { return nil }
        return usage.cost
    }

    /// Retain original period indices so gaps don't shift points relative to the bars.
    package static func chartCostSegments(_ buckets: [UsageBucket]) -> [[(index: Int, cost: Double)]] {
        var segments: [[(index: Int, cost: Double)]] = []
        var segment: [(index: Int, cost: Double)] = []
        for (index, bucket) in buckets.enumerated() {
            if let cost = bucket.resolvedChartCost {
                segment.append((index, cost))
            } else if !segment.isEmpty {
                segments.append(segment)
                segment = []
            }
        }
        if !segment.isEmpty { segments.append(segment) }
        return segments
    }
}

extension UsageAmount {
    package var resolvedChartCost: Double? {
        cost ?? (totalTokens == 0 ? 0 : nil)
    }
}

extension DashboardSnapshot {
    package var resolvedTotalCost: Double? {
        if !models.isEmpty && models.allSatisfy(\.isFullyUnpriced) && (totals.cost ?? 0) <= 0 { return nil }
        let active = overviewBuckets.filter { $0.usage.totalTokens > 0 }
        if !active.isEmpty && active.allSatisfy({ $0.resolvedChartCost == nil }) { return nil }
        return totals.cost
    }
}

extension PopoverSummary {
    public var resolvedTodayCost: Double? {
        guard today.totalTokens > 0 else { return 0 }
        // The projector ends the seven-day series with today's provenance-bearing bucket.
        guard let last = dailyBars.last, last.usage == today else { return today.resolvedChartCost }
        return last.resolvedChartCost
    }

    package var resolvedWeekCost: Double? {
        let active = dailyBars.filter { $0.usage.totalTokens > 0 }
        if !active.isEmpty && active.allSatisfy({ $0.resolvedChartCost == nil }) { return nil }
        return last7d.resolvedChartCost
    }
}
