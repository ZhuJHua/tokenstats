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
        _ samples: [UsageBucket], domain: ClosedRange<Date>, unit: Granularity, calendar: Calendar
    ) -> [UsageBucket] {
        guard !samples.isEmpty else { return [] }
        var byPeriod: [Date: UsageBucket] = [:]
        for sample in samples { byPeriod[unit.periodStart(sample.date, calendar: calendar)] = sample }
        var cursor = unit.periodStart(domain.lowerBound, calendar: calendar)
        var series: [UsageBucket] = []
        while cursor < domain.upperBound {
            series.append(byPeriod[cursor] ?? UsageBucket(
                date: cursor, period: "", usage: UsageAmount(cost: 0), byAgent: [:],
                agentLabel: "", models: [], provenance: .calculated, agentCount: 0))
            guard let next = calendar.dateInterval(of: unit.component, for: cursor)?.end, next > cursor else { break }
            cursor = next
        }
        return series
    }
}

extension UsageAmount {
    package var resolvedChartCost: Double? {
        cost ?? (totalTokens == 0 ? 0 : nil)
    }

    /// Retain original day indices so gaps don't shift points relative to the bars.
    package static func chartCostSegments(_ days: [UsageAmount]) -> [[(index: Int, cost: Double)]] {
        var segments: [[(index: Int, cost: Double)]] = []
        var segment: [(index: Int, cost: Double)] = []
        for (index, day) in days.enumerated() {
            if let cost = day.resolvedChartCost {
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
