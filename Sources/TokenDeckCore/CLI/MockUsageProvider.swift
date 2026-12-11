import Foundation

public struct MockUsageProvider: UsageDataProvider {
    private let load: @Sendable (UsageQueryOptions) async throws -> RawUsagePayload
    public init(load: @escaping @Sendable (UsageQueryOptions) async throws -> RawUsagePayload) { self.load = load }
    public init(data: Data) {
        load = { options in
            var payload = try JSONDecoder().decode(RawUsagePayload.self, from: data)
            payload.options = options
            return payload
        }
    }
    public func checkStatus() async -> CCUsageCLIStatus {
        .ready(command: .init(executableURL: URL(fileURLWithPath: "/preview/ccusage"), prefixArguments: [], displayName: "Preview", isPackageRunner: false), version: "20.1.3")
    }
    public func fetchRawPayload(options: UsageQueryOptions) async throws -> RawUsagePayload { try await load(options) }
}
