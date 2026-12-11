import Foundation

public actor CCUsageCLIProvider: UsageDataProvider {
    public enum Query: String, Sendable { case unified, instances }
    private let resolver: CCUsageExecutableResolver
    private let mode: CCUsageExecutableMode
    private let allowPackageRunners: Bool
    private let runner: CCUsageProcessRunner
    private var version: (command: ResolvedCommand, value: String)?

    public init(mode: CCUsageExecutableMode = .autoDetect, allowPackageRunners: Bool = false,
                resolver: CCUsageExecutableResolver = .init(), runner: CCUsageProcessRunner = .init()) {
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

    public static func arguments(for query: Query, options: UsageQueryOptions) -> [String] {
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
        return args
    }

    public func fetchRawPayload(options: UsageQueryOptions) async throws -> RawUsagePayload {
        let command = try await resolver.resolve(mode, allowPackageRunners: allowPackageRunners)
        @Sendable func query<T: Decodable & Sendable>(_ type: T.Type, _ query: Query) async throws -> T {
            let data = try await runner.run(command, arguments: Self.arguments(for: query, options: options))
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
