import Foundation

protocol TokenFields {
    var inputTokens: Int { get }; var outputTokens: Int { get }
    var cacheReadTokens: Int { get }; var cacheCreationTokens: Int { get }
}
extension TokenFields {
    func amount(cost: Double?, total: Int? = nil) -> UsageAmount {
        .init(input: inputTokens, output: outputTokens, cacheRead: cacheReadTokens, cacheWrite: cacheCreationTokens,
              totalTokens: total ?? (inputTokens + outputTokens + cacheReadTokens + cacheCreationTokens), cost: cost)
    }
}
protocol UsageFields: TokenFields {
    var totalCost: Double? { get }; var totalTokens: Int { get }
    var modelsUsed: [String] { get }; var modelBreakdowns: [CCUsageModelBreakdown] { get }
}
extension UsageFields {
    func amount(showCost: Bool) -> UsageAmount { amount(cost: showCost ? totalCost : nil, total: totalTokens) }
}
extension CCUsagePeriodRow: UsageFields {}
extension CCUsageAgentSlice: UsageFields {}
extension CCUsageSessionRow: UsageFields {}
extension CCUsageProjectDailyRow: UsageFields {}
extension CCUsageTierBreakdown: TokenFields {}
extension CCUsageModelBreakdown: TokenFields {
    var provenance: PricingProvenance {
        if storedCost != nil { return .stored }
        if missingPricing == true { return .unpriced }
        if estimatedPricing == true { return .estimated }
        return .calculated
    }
}
extension ModelSummary {
    package var isFullyUnpriced: Bool { hasUnpricedUsage && !hasPricedUsage }
    package var isPartiallyPriced: Bool { hasUnpricedUsage && hasPricedUsage }

    package func ranksBefore(_ other: ModelSummary, byCost: Bool) -> Bool {
        if byCost && isFullyUnpriced != other.isFullyUnpriced { return !isFullyUnpriced }
        let cost = usage.cost ?? 0
        let otherCost = other.usage.cost ?? 0
        if byCost && cost != otherCost { return cost > otherCost }
        if usage.totalTokens != other.usage.totalTokens { return usage.totalTokens > other.usage.totalTokens }
        if cost != otherCost { return cost > otherCost }
        return name < other.name
    }
}

struct ModelAccumulator {
    var models: [String: ModelSummary] = [:]
    mutating func add(_ rows: [CCUsageModelBreakdown], showCost: Bool) {
        for row in rows {
            let name = row.modelName
            var model = models.removeValue(forKey: name) ?? ModelSummary(name: name)
            model.usage.add(row.amount(cost: showCost ? row.cost : nil))
            let provenance = row.provenance
            if provenance == .unpriced {
                model.hasUnpricedUsage = true
                if (row.cost ?? 0) > 0 { model.hasPricedUsage = true }
            } else {
                model.hasPricedUsage = true
            }
            if provenance.rawValue > model.provenance.rawValue { model.provenance = provenance }
            for tier in row.tierBreakdowns ?? [] { model.tiers[tier.tier, default: .init()].add(tier.amount(cost: nil)) }
            models[name] = model
        }
    }
    func ranked(byCost: Bool) -> [ModelSummary] {
        var result = models.values.sorted { $0.ranksBefore($1, byCost: byCost) }
        let totals = result.reduce(into: UsageAmount()) { $0.add($1.usage) }
        for index in result.indices {
            result[index].colorIndex = index
            result[index].tokenShare = Double(result[index].usage.totalTokens) / Double(max(1, totals.totalTokens))
            if let total = totals.cost, total > 0 { result[index].costShare = result[index].usage.cost.map { $0 / total } }
        }
        return result
    }
}

struct ReportDates {
    let calendar: Calendar
    private var periods: [String: Date] = [:], timestamps: [String: Date] = [:]
    init(_ calendar: Calendar) { self.calendar = calendar }
    mutating func period(_ text: String) -> Date? {
        if let date = periods[text] { return date }
        let parts = text.split(separator: "-")
        guard (2...3).contains(parts.count), let year = Int(parts[0]), let month = Int(parts[1]),
              let day = parts.count == 3 ? Int(parts[2]) : 1,
              let date = calendar.date(from: DateComponents(year: year, month: month, day: day)) else { return nil }
        periods[text] = date
        return date
    }
    mutating func instant(_ text: String?) -> Date? {
        guard let text else { return nil }
        if let date = timestamps[text] { return date }
        let date = (try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(text)) ?? (try? Date.ISO8601FormatStyle().parse(text))
        timestamps[text] = date
        return date
    }
}
