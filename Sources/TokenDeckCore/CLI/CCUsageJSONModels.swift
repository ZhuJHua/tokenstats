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

public struct CCUsageBlocksReport: Codable, Equatable, Sendable {
    public var blocks: [CCUsageBlock]

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        blocks = try values.decodeIfPresent([CCUsageBlock].self, forKey: .blocks) ?? []
    }
}

public struct CCUsageBlock: Codable, Equatable, Sendable {
    public var id: String
    public var startTime: String
    public var endTime: String
    public var actualEndTime: String?
    public var isActive: Bool
    public var isGap: Bool
    public var entries: Int
    public var models: [String]
    public var tokenCounts: CCUsageBlockTokenCounts
    public var totalTokens: Int
    public var costUSD: Double?
    public var burnRate: CCUsageBurnRate?
    public var projection: CCUsageProjection?
    public var tokenLimitStatus: CCUsageTokenLimitStatus?
    public var usageLimitResetTime: String?

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        startTime = try values.decode(String.self, forKey: .startTime)
        endTime = try values.decode(String.self, forKey: .endTime)
        actualEndTime = try values.decodeIfPresent(String.self, forKey: .actualEndTime)
        isActive = try values.decode(Bool.self, forKey: .isActive)
        isGap = try values.decode(Bool.self, forKey: .isGap)
        entries = try values.decode(Int.self, forKey: .entries)
        models = try values.decodeIfPresent([String].self, forKey: .models) ?? []
        tokenCounts = try values.decode(CCUsageBlockTokenCounts.self, forKey: .tokenCounts)
        totalTokens = try values.decode(Int.self, forKey: .totalTokens)
        costUSD = try values.decodeIfPresent(Double.self, forKey: .costUSD)
        burnRate = try values.decodeIfPresent(CCUsageBurnRate.self, forKey: .burnRate)
        projection = try values.decodeIfPresent(CCUsageProjection.self, forKey: .projection)
        tokenLimitStatus = try values.decodeIfPresent(CCUsageTokenLimitStatus.self, forKey: .tokenLimitStatus)
        usageLimitResetTime = try values.decodeIfPresent(String.self, forKey: .usageLimitResetTime)
    }
}

public struct CCUsageBlockTokenCounts: Codable, Equatable, Sendable {
    public var inputTokens: Int
    public var outputTokens: Int
    public var cacheCreationInputTokens: Int
    public var cacheReadInputTokens: Int
}

public struct CCUsageBurnRate: Codable, Equatable, Sendable {
    public var tokensPerMinute: Double
    public var tokensPerMinuteForIndicator: Double?
    public var costPerHour: Double?
}

public struct CCUsageProjection: Codable, Equatable, Sendable {
    public var totalTokens: Int
    public var totalCost: Double?
    public var remainingMinutes: Double
}

public struct CCUsageTokenLimitStatus: Codable, Equatable, Sendable {
    public var limit: Int
    public var projectedUsage: Int
    public var percentUsed: Double
    public var status: CCUsageLimitState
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

public enum CCUsageLimitState: Codable, Equatable, Sendable {
    case ok, warning, exceeds, unknown(String)

    public init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer().decode(String.self)
        switch value.lowercased() {
        case "ok": self = .ok
        case "warning": self = .warning
        case "exceeds": self = .exceeds
        default: self = .unknown(value)
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .ok: try container.encode("ok")
        case .warning: try container.encode("warning")
        case .exceeds: try container.encode("exceeds")
        case .unknown(let value): try container.encode(value)
        }
    }
}
