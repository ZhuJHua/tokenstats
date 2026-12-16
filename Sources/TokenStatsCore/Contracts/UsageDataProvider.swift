import Foundation

public enum UsageFetchResult: Equatable, Sendable {
    case updated(RawUsagePayload, contentDigest: String?)
    case unchanged(fetchedAt: Date)
}

public protocol UsageDataProvider: Sendable {
    func checkStatus() async -> CCUsageCLIStatus
    func fetchRawPayload(options: UsageQueryOptions) async throws -> RawUsagePayload
    func fetchRawPayloadIfChanged(options: UsageQueryOptions, previousDigest: String?) async throws -> UsageFetchResult
}

public extension UsageDataProvider {
    func fetchRawPayloadIfChanged(options: UsageQueryOptions, previousDigest: String?) async throws -> UsageFetchResult {
        .updated(try await fetchRawPayload(options: options), contentDigest: nil)
    }
}

public struct UsageQueryOptions: Hashable, Codable, Sendable {
    public var costMode: CostMode = .auto
    public var offline = true
    public var timezoneIdentifier: String?
    public var startOfWeek: String?
    public var sinceYYYYMMDD: String?
    public var untilYYYYMMDD: String?
    public var includeProjects = true
    public init() {}
}

public struct RawUsagePayload: Codable, Equatable, Sendable {
    public var unified: CCUsageUnifiedReport
    public var instances: CCUsageInstancesReport?
    public var fetchedAt: Date
    public var cliVersion: String?
    public var options: UsageQueryOptions
    public var warnings: [String]

    public init(unified: CCUsageUnifiedReport,
                instances: CCUsageInstancesReport? = nil, fetchedAt: Date, cliVersion: String? = nil,
                options: UsageQueryOptions = .init(), warnings: [String] = []) {
        self.unified = unified
        self.instances = instances
        self.fetchedAt = fetchedAt
        self.cliVersion = cliVersion
        self.options = options
        self.warnings = warnings
    }

    public func retainingFailedReports(from previous: Self?) -> Self {
        guard let previous, options.costMode == previous.options.costMode else { return self }
        var merged = self
        if instances == nil, options.includeProjects, warnings.contains(where: { $0.hasPrefix("instances:") }) {
            merged.instances = previous.instances
        }
        return merged
    }
}
