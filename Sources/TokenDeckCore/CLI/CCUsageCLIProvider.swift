import Foundation

public actor CCUsageCLIProvider: UsageDataProvider {
    public enum Query: String, Sendable { case unified, instances }
    private let resolver: CCUsageExecutableResolver
    private let mode: CCUsageExecutableMode
    private let allowPackageRunners: Bool
    private let runner: CCUsageProcessRunner
    private let pricingStore: PricingCatalogStore?
    private let configMerger: CCUsageConfigMerger
    private struct DeltaCacheKey: Equatable {
        let syncedAt: Date
        let executableURL: URL
        let offline: Bool
    }
    private var deltaCacheKey: DeltaCacheKey?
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
        let key = DeltaCacheKey(syncedAt: catalog.syncedAt, executableURL: command.executableURL, offline: options.offline)
        if deltaCacheKey != key {
            cachedDeltaModels = [:]
            deltaCacheKey = key
        }
        let active = cachedDeltaModels
        let warning = "pricing-config: Could not apply synced prices."
        var first: RawUsagePayload
        if active.isEmpty {
            first = try await runReports(command, options: options, configPath: nil)
        } else {
            do {
                first = try await runConfigured(command, options: options, overrides: active)
            } catch {
                try Self.rethrowCancellation(error)
                if deltaCacheKey == key { cachedDeltaModels = [:] }
                var fallback = try await runReports(command, options: options, configPath: nil)
                fallback.warnings.append(warning)
                return fallback
            }
        }
        guard deltaCacheKey == key else { return first }
        let models = first.unified.pricingStatus
        var updated = active
        for name in models.missing where active[name] == nil {
            guard let entry = catalog.pricing(for: name),
                  !models.priced.contains(where: { PricingOverrideMatcher.matches(overrideKey: name, modelName: $0) })
            else { continue }
            updated[name] = entry
        }
        guard updated.count > active.count else { return first }
        do {
            let retry = try await runConfigured(command, options: options, overrides: updated)
            if deltaCacheKey == key { cachedDeltaModels.merge(updated) { _, new in new } }
            return retry
        } catch {
            try Self.rethrowCancellation(error)
            first.warnings.append(warning)
            return first
        }
    }

    private static func rethrowCancellation(_ error: Error) throws {
        if error is CancellationError || error as? CCUsageError == .cancelled { throw error }
        try Task.checkCancellation()
    }

    private func runConfigured(_ command: ResolvedCommand, options: UsageQueryOptions,
                               overrides: [String: ModelPricingEntry]) async throws -> RawUsagePayload {
        try Task.checkCancellation()
        // Re-read user settings on warm passes too, since they can change outside TokenDeck.
        try configMerger.write(overrides: overrides)
        return try await runReports(command, options: options, configPath: configMerger.mergedConfigURL.path)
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
    var pricingStatus: (missing: Set<String>, priced: Set<String>) {
        var missing = Set(totals.unpricedModels ?? [])
        var priced = Set<String>()
        var used = Set<String>()
        func collect(_ breakdowns: [CCUsageModelBreakdown], _ models: [String]) {
            used.formUnion(models)
            for model in breakdowns {
                if model.missingPricing == true { missing.insert(model.modelName) }
                else { priced.insert(model.modelName) }
            }
        }
        for rows in [daily, weekly, monthly] {
            for row in rows {
                collect(row.modelBreakdowns, row.modelsUsed)
                for slice in row.agents { collect(slice.modelBreakdowns, slice.modelsUsed) }
            }
        }
        for row in session { collect(row.modelBreakdowns, row.modelsUsed) }
        priced.formUnion(used.subtracting(missing))
        return (missing, priced)
    }
}
