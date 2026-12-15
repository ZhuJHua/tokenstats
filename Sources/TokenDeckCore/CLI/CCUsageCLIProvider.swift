import Foundation

public actor CCUsageCLIProvider: UsageDataProvider {
    public enum Query: String, Sendable { case unified, instances }
    private let resolver: CCUsageExecutableResolver
    private let mode: CCUsageExecutableMode
    private let allowPackageRunners: Bool
    private let runner: CCUsageProcessRunner
    private let pricingStore: PricingCatalogStore?
    private let configMerger: CCUsageConfigMerger
    private var deltaSyncedAt: Date?
    private var cachedDeltaModels: [String: ModelPricingEntry] = [:]
    private var version: (command: ResolvedCommand, value: String)?

    public init(mode: CCUsageExecutableMode = .bundled, allowPackageRunners: Bool = false,
                resolver: CCUsageExecutableResolver = .init(), runner: CCUsageProcessRunner = .init(),
                pricingStore: PricingCatalogStore? = nil, mergedConfigURL: URL? = nil, userConfigURLs: [URL]? = nil) {
        self.pricingStore = pricingStore
        configMerger = CCUsageConfigMerger(mergedConfigURL: mergedConfigURL, userConfigURLs: userConfigURLs)
        self.mode = mode
        self.allowPackageRunners = allowPackageRunners
        self.resolver = resolver
        self.runner = runner
    }

    public func checkStatus() async -> CCUsageCLIStatus {
        var resolved: ResolvedCommand?
        do {
            let command = try await resolver.resolve(mode, allowPackageRunners: allowPackageRunners)
            resolved = command
            let value = try await resolver.probeVersion(command)
            version = (command, value)
            return .ready(command: command, version: value)
        } catch CCUsageError.notInstalled { return .missing }
        catch { return .error(command: resolved, diagnostic: String(describing: error)) }
    }

    public static func arguments(for query: Query, options: UsageQueryOptions, configPath: String? = nil) -> [String] {
        var args: [String]
        switch query {
        case .unified: args = ["daily", "--sections", "daily,weekly,monthly,session", "--by-agent", "--breakdown", "--json"]
        case .instances: args = ["claude", "daily", "--instances", "--json"]
        }
        if options.offline { args.append("--offline") }
        args += options.costMode == .hide ? ["--no-cost"] : ["--mode", options.costMode.rawValue]
        for (flag, value) in [("--timezone", options.timezoneIdentifier), ("--start-of-week", options.startOfWeek),
                              ("--since", options.sinceYYYYMMDD), ("--until", options.untilYYYYMMDD)] {
            if let value { args += [flag, value] }
        }
        if let configPath { args += ["--config", configPath] }
        return args
    }

    public func fetchRawPayload(options: UsageQueryOptions) async throws -> RawUsagePayload {
        let command = try await resolver.resolve(mode, allowPackageRunners: allowPackageRunners)
        guard options.costMode != .hide, let catalog = await pricingStore?.load(), catalog.modelCount > 0 else {
            return try await runReports(command, options: options, configPath: nil)
        }
        if deltaSyncedAt != catalog.syncedAt {
            cachedDeltaModels = [:]
            deltaSyncedAt = catalog.syncedAt
        }
        let active = cachedDeltaModels
        let path = configMerger.mergedConfigURL.path
        // Re-read the user's settings even on a warm pass, in case they changed outside TokenDeck.
        if !active.isEmpty { try configMerger.write(overrides: active) }
        let first = try await runReports(command, options: options, configPath: active.isEmpty ? nil : path)
        guard deltaSyncedAt == catalog.syncedAt else { return first }
        var updated = cachedDeltaModels
        var needsRetry = false
        for name in first.unified.missingModels where active[name] == nil {
            if let entry = catalog.pricing(for: name) {
                updated[name] = entry
                needsRetry = true
            }
        }
        guard needsRetry else { return first }
        try configMerger.write(overrides: updated)
        cachedDeltaModels = updated
        return try await runReports(command, options: options, configPath: path)
    }

    private func runReports(_ command: ResolvedCommand, options: UsageQueryOptions,
                            configPath: String?) async throws -> RawUsagePayload {
        @Sendable func query<T: Decodable & Sendable>(_ type: T.Type, _ query: Query) async throws -> T {
            let data = try await runner.run(command, arguments: Self.arguments(for: query, options: options, configPath: configPath))
            do { return try JSONDecoder().decode(type, from: data) }
            catch { throw CCUsageError.invalidJSON(context: "\(query.rawValue): \(error)") }
        }
        @Sendable func optional<T: Decodable & Sendable>(_ type: T.Type, _ kind: Query) async -> (T?, String?) {
            do { return (try await query(type, kind), nil) }
            catch { return (nil, "\(kind.rawValue): \(error)") }
        }
        async let primary = query(CCUsageUnifiedReport.self, .unified)
        async let projects = options.includeProjects ? optional(CCUsageInstancesReport.self, .instances) : (nil, nil)
        let (report, p) = try await (primary, projects)
        if Task.isCancelled { throw CCUsageError.cancelled }
        return .init(unified: report, instances: p.0, fetchedAt: Date(),
                     cliVersion: version?.command == command ? version?.value : nil, options: options,
                     warnings: [p.1].compactMap { $0 })
    }
}

private extension CCUsageUnifiedReport {
    var missingModels: Set<String> {
        var names = Set(totals.unpricedModels ?? [])
        func collect(_ breakdowns: [CCUsageModelBreakdown]) {
            for model in breakdowns where model.missingPricing == true { names.insert(model.modelName) }
        }
        for rows in [daily, weekly, monthly] {
            for row in rows {
                collect(row.modelBreakdowns)
                for slice in row.agents { collect(slice.modelBreakdowns) }
            }
        }
        for row in session { collect(row.modelBreakdowns) }
        return names
    }
}
