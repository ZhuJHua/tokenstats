import CryptoKit
import Foundation

public actor CCUsageCLIProvider: UsageDataProvider {
    public enum Query: String, Sendable { case unified, instances }
    private let resolver: CCUsageExecutableResolver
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
    private var checkedMissingModels: Set<String> = []
    // Retain only the small delta for a rejected retry. Recheck the plain report before trying it again.
    private var rejectedRetry: (baseDigest: String, fallbackDigest: String, overrides: [String: ModelPricingEntry])?
    package private(set) var decodeCount = 0
    private var version: (command: ResolvedCommand, value: String)?

    public init(resolver: CCUsageExecutableResolver = .init(), runner: CCUsageProcessRunner = .init(),
                pricingStore: PricingCatalogStore? = nil, mergedConfigURL: URL? = nil, userConfigURLs: [URL]? = nil) {
        self.pricingStore = pricingStore
        configMerger = CCUsageConfigMerger(mergedConfigURL: mergedConfigURL, userConfigURLs: userConfigURLs)
        self.resolver = resolver
        self.runner = runner
    }

    public func checkStatus() async -> CCUsageCLIStatus {
        var resolved: ResolvedCommand?
        do {
            let command = try await resolver.resolve()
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
        let result = try await fetchRawPayloadIfChanged(options: options, previousDigest: nil)
        guard case .updated(let payload, _) = result else {
            preconditionFailure("An unconditional fetch always produces a payload")
        }
        return payload
    }

    public func fetchRawPayloadIfChanged(options: UsageQueryOptions, previousDigest: String?) async throws -> UsageFetchResult {
        let command = try await resolver.resolve()
        let meta = options.costMode == .hide ? nil : await pricingStore?.loadMeta()
        let key = meta.map { DeltaCacheKey(syncedAt: $0.syncedAt, executableURL: command.executableURL, offline: options.offline) }
        if deltaCacheKey != key {
            cachedDeltaModels = [:]
            checkedMissingModels = []
            rejectedRetry = nil
            deltaCacheKey = key
        }

        let active = cachedDeltaModels
        let pending = rejectedRetry?.fallbackDigest == previousDigest ? rejectedRetry : nil
        let warning = "pricing-config: Could not apply synced prices."
        let first: UsageFetchResult
        do {
            first = try await runReports(command, options: options, meta: meta, overrides: active,
                                         previousDigest: pending?.baseDigest ?? previousDigest)
        } catch {
            guard !active.isEmpty else { throw error }
            try Self.rethrowCancellation(error)
            if deltaCacheKey == key {
                rejectedRetry = nil
                checkedMissingModels.subtract(active.keys)
                cachedDeltaModels = [:]
            }
            return try await runReports(command, options: options, meta: meta, overrides: [:],
                                        previousDigest: previousDigest, warning: warning)
        }
        guard let key, deltaCacheKey == key, let pricingStore, let meta, meta.modelCount > 0 else { return first }
        let updated: [String: ModelPricingEntry]
        switch first {
        case .unchanged:
            guard let pending else { return first }
            updated = pending.overrides
        case .updated(let payload, _):
            let candidates = pricingCandidates(in: payload.unified, excluding: active)
            guard !candidates.isEmpty else { return first }
            let matches = await pricingStore.lookupOverrides(for: candidates)
            try Task.checkCancellation()
            guard deltaCacheKey == key else { return first }
            guard let matches else { return .updated(payload, contentDigest: nil) }
            // Remember misses immediately. A rejected or cancelled config must remain retryable.
            checkedMissingModels.formUnion(candidates.subtracting(matches.keys))
            guard !matches.isEmpty else { return first }
            updated = active.merging(matches) { _, new in new }
        }
        do {
            let retry = try await runReports(command, options: options, meta: meta, overrides: updated,
                                             previousDigest: previousDigest)
            if deltaCacheKey == key {
                cachedDeltaModels.merge(updated) { _, new in new }
                checkedMissingModels.formUnion(updated.keys)
                rejectedRetry = nil
            }
            // A configured run may pick up newer logs. Leave another pricing pass possible.
            if case .updated(let payload, _) = retry,
               !pricingCandidates(in: payload.unified, excluding: updated).isEmpty {
                return .updated(payload, contentDigest: nil)
            }
            return retry
        } catch {
            try Self.rethrowCancellation(error)
            guard case .updated(var payload, let digest?) = first else { return first }
            let fallbackDigest = Self.withWarning(warning, digest: digest)
            if deltaCacheKey == key { rejectedRetry = (digest, fallbackDigest, updated) }
            if fallbackDigest == previousDigest { return .unchanged(fetchedAt: Date()) }
            payload.warnings.append(warning)
            return .updated(payload, contentDigest: fallbackDigest)
        }
    }

    private func pricingCandidates(in report: CCUsageUnifiedReport,
                                   excluding overrides: [String: ModelPricingEntry]) -> Set<String> {
        let models = report.pricingStatus
        return models.missing.filter { name in
            overrides[name] == nil && !checkedMissingModels.contains(name) &&
            !models.priced.contains { PricingOverrideMatcher.matches(overrideKey: name, modelName: $0) }
        }
    }

    private static func rethrowCancellation(_ error: Error) throws {
        if error is CancellationError || error as? CCUsageError == .cancelled { throw error }
        try Task.checkCancellation()
    }

    private struct RawReports {
        let unified: Data
        let instances: Data?
        let instancesWarning: String?
    }

    private func runRawReports(_ command: ResolvedCommand, options: UsageQueryOptions,
                               configPath: String?) async throws -> RawReports {
        @Sendable func query(_ kind: Query) async throws -> Data {
            try await runner.run(command, arguments: Self.arguments(for: kind, options: options, configPath: configPath))
        }
        @Sendable func optionalProjects() async -> (Data?, String?) {
            guard options.includeProjects else { return (nil, nil) }
            do { return (try await query(.instances), nil) }
            catch { return (nil, "instances: \(error)") }
        }
        async let primary = query(.unified)
        async let projects = optionalProjects()
        let (unified, optional) = try await (primary, projects)
        if Task.isCancelled { throw CCUsageError.cancelled }
        return RawReports(unified: unified, instances: optional.0, instancesWarning: optional.1)
    }

    private struct DigestContext: Encodable {
        let options: UsageQueryOptions
        let cliVersion: String?
        let syncedAt: Date?
        let modelCount: Int?
        let hasAllSources: Bool?
        let instancesWarning: String?
    }

    private static func hex(_ digest: SHA256.Digest) -> String {
        digest.map { String(format: "%02x", $0) }.joined()
    }

    // The first pass can fail to apply new prices after its raw buffers have been released.
    private static func withWarning(_ warning: String, digest: String) -> String {
        hex(SHA256.hash(data: Data((digest + warning).utf8)))
    }

    private func runReports(_ command: ResolvedCommand, options: UsageQueryOptions, meta: PricingCatalogMeta?,
                            overrides: [String: ModelPricingEntry], previousDigest: String?,
                            warning: String? = nil) async throws -> UsageFetchResult {
        try Task.checkCancellation()
        let prices = overrides.isEmpty ? nil : try configMerger.writeAndReturnPrices(overrides: overrides)
        let reports = try await runRawReports(command, options: options,
                                              configPath: prices == nil ? nil : configMerger.mergedConfigURL.path)
        let cliVersion = version?.command == command ? version?.value : nil
        let context = DigestContext(options: options, cliVersion: cliVersion, syncedAt: meta?.syncedAt,
                                    modelCount: meta?.modelCount, hasAllSources: meta?.hasAllSources,
                                    instancesWarning: reports.instancesWarning)
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        var hash = SHA256()
        func append(_ data: Data) {
            withUnsafeBytes(of: UInt64(data.count).bigEndian) { hash.update(bufferPointer: $0) }
            hash.update(data: data)
        }
        append(try encoder.encode(context))
        append(prices ?? Data())
        append(reports.unified)
        // includeProjects and instancesWarning distinguish skipped, failed and empty output.
        if let instances = reports.instances { append(instances) }
        let baseDigest = Self.hex(hash.finalize())
        let digest = warning.map { Self.withWarning($0, digest: baseDigest) } ?? baseDigest
        if digest == previousDigest { return .unchanged(fetchedAt: Date()) }

        var payload = try decodeReports(reports, options: options, cliVersion: cliVersion)
        if let warning { payload.warnings.append(warning) }
        return .updated(payload, contentDigest: digest)
    }

    private func decodeReports(_ reports: RawReports, options: UsageQueryOptions, cliVersion: String?) throws -> RawUsagePayload {
        decodeCount += 1
        func decode<T: Decodable>(_ type: T.Type, from data: Data, query: Query) throws -> T {
            do { return try JSONDecoder().decode(type, from: data) }
            catch { throw CCUsageError.invalidJSON(context: "\(query.rawValue): \(error)") }
        }
        let unified = try decode(CCUsageUnifiedReport.self, from: reports.unified, query: .unified)
        var instances: CCUsageInstancesReport?
        var warnings = [reports.instancesWarning].compactMap { $0 }
        if let data = reports.instances {
            do { instances = try decode(CCUsageInstancesReport.self, from: data, query: .instances) }
            catch { warnings.append("instances: \(error)") }
        }
        return .init(unified: unified, instances: instances, fetchedAt: Date(),
                     cliVersion: cliVersion, options: options, warnings: warnings)
    }
}

extension CCUsageUnifiedReport {
    package var pricingStatus: (missing: Set<String>, priced: Set<String>) {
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
