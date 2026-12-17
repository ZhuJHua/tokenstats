import Foundation

public enum Granularity: String, Codable, Sendable { case daily, weekly, monthly }
public enum UsageSort: String, Codable, Sendable { case tokens, cost, lastActive, name }
public struct DashboardFilter: Sendable, Equatable {
    public var timeRange: TimeRange = .last7d
    public var agent: String?
    public var costMode: CostMode = .auto
    public var granularity: Granularity = .daily
    public var dailyBudget: Double?
    public var sessionSearch: String?
    public var sort: UsageSort = .lastActive
    public init() {}
}
public struct UsageAmount: Codable, Equatable, Sendable {
    public var input = 0, output = 0, cacheRead = 0, cacheWrite = 0, totalTokens = 0
    public var cost: Double?
    public var cacheHitPercent: Double { 100 * Double(cacheRead) / Double(max(1, input + cacheRead + cacheWrite)) }
    mutating func add(_ other: Self) {
        input += other.input
        output += other.output
        cacheRead += other.cacheRead
        cacheWrite += other.cacheWrite
        totalTokens += other.totalTokens
        if let value = other.cost { cost = (cost ?? 0) + value }
    }
}
public struct AgentSummary: Codable, Equatable, Sendable {
    public let id: String, displayName: String
    public let tokens: Int
}
public struct AgentUsageSummary: Codable, Equatable, Sendable {
    public let id: String, displayName: String
    public let usage: UsageAmount
    public let resolvedCost: Double?
    public let tokenShare: Double, costShare: Double?
}
public struct PeriodInspection: Equatable, Sendable {
    public let date: Date
    public let unit: Granularity
    public let range: Range<Date>
    public let clipRange: Range<Date>?
    public let agent: String?
    public let usage: UsageAmount
    public let resolvedCost: Double?
    public let byAgent: [AgentUsageSummary]
    public let models: [ModelSummary]
    public let activeSessionCount: Int
    public let latestActivity: Date?
    public let estimatedCacheSavings: Double?
    public let vs7dAveragePercent: Double?
}
public struct UsageBucket: Codable, Equatable, Sendable {
    public let date: Date, period: String, usage: UsageAmount, byAgent: [String: UsageAmount]
    public let agentLabel: String, models: [String], provenance: PricingProvenance
    public var agentCount: Int? = nil

    public func agentSummary(locale: Locale) -> String {
        // Older snapshots stored only the display label.
        let count = agentCount ?? Int(agentLabel.split(separator: " ").first ?? "")
        guard let count else { return agentLabel }
        return L10n.agentSummary(count: count, singleName: agentLabel, locale: locale)
    }
}
// When sources disagree, a recorded charge wins, then missing pricing, then estimates.
public enum PricingProvenance: Int, Codable, Sendable { case calculated, estimated, unpriced, stored }
public struct ModelSummary: Codable, Equatable, Sendable {
    public let name: String
    public var usage = UsageAmount(), provenance = PricingProvenance.calculated
    public var hasPricedUsage = false, hasUnpricedUsage = false
    public var tiers: [String: UsageAmount] = [:]
    public var costShare: Double?, tokenShare = 0.0, colorIndex = 0
    public var dollarsPerMillion: Double? { usage.totalTokens > 0 ? usage.cost.map { $0 * 1_000_000 / Double(usage.totalTokens) } : nil }
}
public struct UsageRecord: Codable, Equatable, Sendable {
    public let id: String, name: String, agent: String, path: String?
    public let firstActive: Date?, lastActive: Date, daysActive: Int?
    public let usage: UsageAmount, models: [String], modelMix: [ModelSummary]
}
public struct ActivityCell: Codable, Equatable, Sendable {
    public let date: Date, tokens: Int, cost: Double?, intensity: Int
}
public struct Heatmap: Codable, Equatable, Sendable {
    public let weeks: [[ActivityCell]], monthLabels: [Int: String]
}
public struct PopoverSummary: Codable, Equatable, Sendable {
    public let today: UsageAmount, last7d: UsageAmount, last30d: UsageAmount
    public let dailyBars: [UsageBucket], topModels: [ModelSummary]
}
public struct TrendPoint: Codable, Equatable, Sendable { public let date: Date, value: Double, totalTokens: Int? }
public struct DashboardSnapshot: Codable, Equatable, Sendable {
    public let range: Range<Date>, rangeLabel: String, availableAgents: [AgentSummary], costVisible: Bool
    public let isSingleDay: Bool, isToday: Bool
    public let totals: UsageAmount, priorDayUsage: UsageAmount?, priorDayResolvedCost: Double?, unfilteredDayResolvedCost: Double?, costDeltaPercent: Double?, tokenDeltaPercent: Double?, costSparkline: [Double]
    public let estimatedCacheSavings: Double?, activeAgentCount: Int
    public let activeDays: Int, peakDayCost: Double?, peakDayTokens: Int?, dailyAvgTokens: Double?
    public let contextRange: Range<Date>, contextBuckets: [UsageBucket], context7dAvgCost: Double?, context7dAvgTokens: Double?
    public let agentBreakdown: [AgentUsageSummary], activeSessionCount: Int, latestActivity: Date?
    public let overviewBuckets: [UsageBucket], ledger: [UsageBucket], trend: [TrendPoint], trendAverage: Double?, dailyBudget: Double?
    public let models: [ModelSummary], donut: [ModelSummary], heatmap: Heatmap
    public let sessions: [UsageRecord], projects: [UsageRecord], overviewProjects: [UsageRecord]
    public let popover: PopoverSummary
}
