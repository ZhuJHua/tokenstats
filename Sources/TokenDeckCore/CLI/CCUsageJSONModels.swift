import Foundation

public struct CCUsageUnifiedReport: Codable, Equatable, Sendable {
    public var daily: [CCUsagePeriodRow]
    public var weekly: [CCUsagePeriodRow]
    public var monthly: [CCUsagePeriodRow]
    public var session: [CCUsageSessionRow]
    public var totals: CCUsageTotals

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        daily = try values.decodeIfPresent([CCUsagePeriodRow].self, forKey: .daily) ?? []
        weekly = try values.decodeIfPresent([CCUsagePeriodRow].self, forKey: .weekly) ?? []
        monthly = try values.decodeIfPresent([CCUsagePeriodRow].self, forKey: .monthly) ?? []
        session = try values.decodeIfPresent([CCUsageSessionRow].self, forKey: .session) ?? []
        totals = try values.decode(CCUsageTotals.self, forKey: .totals)
    }
}

public struct CCUsagePeriodRow: Codable, Equatable, Sendable {
    public var period: String
    public var agent: String
    public var agents: [CCUsageAgentSlice]
    public var metadata: CCUsagePeriodMetadata?
    public var inputTokens: Int
    public var outputTokens: Int
    public var cacheCreationTokens: Int
    public var cacheReadTokens: Int
    public var totalTokens: Int
    public var totalCost: Double?
    public var modelsUsed: [String]
    public var modelBreakdowns: [CCUsageModelBreakdown]

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        period = try values.decode(String.self, forKey: .period)
        agent = try values.decode(String.self, forKey: .agent)
        agents = try values.decodeIfPresent([CCUsageAgentSlice].self, forKey: .agents) ?? []
        metadata = try values.decodeIfPresent(CCUsagePeriodMetadata.self, forKey: .metadata)
        inputTokens = try values.decode(Int.self, forKey: .inputTokens)
        outputTokens = try values.decode(Int.self, forKey: .outputTokens)
        cacheCreationTokens = try values.decode(Int.self, forKey: .cacheCreationTokens)
        cacheReadTokens = try values.decode(Int.self, forKey: .cacheReadTokens)
        totalTokens = try values.decode(Int.self, forKey: .totalTokens)
        totalCost = try values.decodeIfPresent(Double.self, forKey: .totalCost)
        modelsUsed = try values.decodeIfPresent([String].self, forKey: .modelsUsed) ?? []
        modelBreakdowns = try values.decodeIfPresent([CCUsageModelBreakdown].self, forKey: .modelBreakdowns) ?? []
    }
}

public struct CCUsageAgentSlice: Codable, Equatable, Sendable {
    public var agent: String
    public var inputTokens: Int
    public var outputTokens: Int
    public var cacheCreationTokens: Int
    public var cacheReadTokens: Int
    public var totalTokens: Int
    public var totalCost: Double?
    public var modelsUsed: [String]
    public var modelBreakdowns: [CCUsageModelBreakdown]

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        agent = try values.decode(String.self, forKey: .agent)
        inputTokens = try values.decode(Int.self, forKey: .inputTokens)
        outputTokens = try values.decode(Int.self, forKey: .outputTokens)
        cacheCreationTokens = try values.decode(Int.self, forKey: .cacheCreationTokens)
        cacheReadTokens = try values.decode(Int.self, forKey: .cacheReadTokens)
        totalTokens = try values.decode(Int.self, forKey: .totalTokens)
        totalCost = try values.decodeIfPresent(Double.self, forKey: .totalCost)
        modelsUsed = try values.decodeIfPresent([String].self, forKey: .modelsUsed) ?? []
        modelBreakdowns = try values.decodeIfPresent([CCUsageModelBreakdown].self, forKey: .modelBreakdowns) ?? []
    }
}

public struct CCUsageSessionRow: Codable, Equatable, Sendable {
    public var period: String
    public var agent: String
    public var metadata: CCUsageSessionMetadata?
    public var inputTokens: Int
    public var outputTokens: Int
    public var cacheCreationTokens: Int
    public var cacheReadTokens: Int
    public var totalTokens: Int
    public var totalCost: Double?
    public var modelsUsed: [String]
    public var modelBreakdowns: [CCUsageModelBreakdown]

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        period = try values.decode(String.self, forKey: .period)
        agent = try values.decode(String.self, forKey: .agent)
        metadata = try values.decodeIfPresent(CCUsageSessionMetadata.self, forKey: .metadata)
        inputTokens = try values.decode(Int.self, forKey: .inputTokens)
        outputTokens = try values.decode(Int.self, forKey: .outputTokens)
        cacheCreationTokens = try values.decode(Int.self, forKey: .cacheCreationTokens)
        cacheReadTokens = try values.decode(Int.self, forKey: .cacheReadTokens)
        totalTokens = try values.decode(Int.self, forKey: .totalTokens)
        totalCost = try values.decodeIfPresent(Double.self, forKey: .totalCost)
        modelsUsed = try values.decodeIfPresent([String].self, forKey: .modelsUsed) ?? []
        modelBreakdowns = try values.decodeIfPresent([CCUsageModelBreakdown].self, forKey: .modelBreakdowns) ?? []
    }
}

public struct CCUsagePeriodMetadata: Codable, Equatable, Sendable {
    public var agents: [String]?
}

public struct CCUsageSessionMetadata: Codable, Equatable, Sendable {
    public var lastActivity: String?
    public var reasoningOutputTokens: Int?
}

public struct CCUsageModelBreakdown: Codable, Equatable, Sendable {
    public var modelName: String
    public var inputTokens: Int
    public var outputTokens: Int
    public var cacheCreationTokens: Int
    public var cacheReadTokens: Int
    public var cacheCreation1hTokens: Int?
    public var cost: Double?
    public var storedCost: Double?
    public var missingPricing: Bool?
    public var estimatedPricing: Bool?
    public var tierBreakdowns: [CCUsageTierBreakdown]?
}

public struct CCUsageTierBreakdown: Codable, Equatable, Sendable {
    public var tier: String
    public var inputTokens: Int
    public var outputTokens: Int
    public var cacheCreationTokens: Int
    public var cacheReadTokens: Int
}

public struct CCUsageTotals: Codable, Equatable, Sendable {
    public var inputTokens: Int
    public var outputTokens: Int
    public var cacheCreationTokens: Int
    public var cacheReadTokens: Int
    public var totalTokens: Int
    public var totalCost: Double?
    public var unpricedModels: [String]?
    public var estimatedModels: [String]?
}

public struct CCUsageInstancesReport: Codable, Equatable, Sendable {
    public var projects: [String:[CCUsageProjectDailyRow]]
    public var totals: CCUsageTotals

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        projects = try values.decodeIfPresent([String:[CCUsageProjectDailyRow]].self, forKey: .projects) ?? [:]
        totals = try values.decode(CCUsageTotals.self, forKey: .totals)
    }
}

public struct CCUsageProjectDailyRow: Codable, Equatable, Sendable {
    public var date: String
    public var project: String
    public var inputTokens: Int
    public var outputTokens: Int
    public var cacheCreationTokens: Int
    public var cacheReadTokens: Int
    public var totalTokens: Int
    public var totalCost: Double?
    public var modelsUsed: [String]
    public var modelBreakdowns: [CCUsageModelBreakdown]

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        date = try values.decode(String.self, forKey: .date)
        project = try values.decode(String.self, forKey: .project)
        inputTokens = try values.decode(Int.self, forKey: .inputTokens)
        outputTokens = try values.decode(Int.self, forKey: .outputTokens)
        cacheCreationTokens = try values.decode(Int.self, forKey: .cacheCreationTokens)
        cacheReadTokens = try values.decode(Int.self, forKey: .cacheReadTokens)
        totalTokens = try values.decode(Int.self, forKey: .totalTokens)
        totalCost = try values.decodeIfPresent(Double.self, forKey: .totalCost)
        modelsUsed = try values.decodeIfPresent([String].self, forKey: .modelsUsed) ?? []
        modelBreakdowns = try values.decodeIfPresent([CCUsageModelBreakdown].self, forKey: .modelBreakdowns) ?? []
    }
}
