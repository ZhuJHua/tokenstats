import Foundation

public actor RefreshCoordinator {
    public typealias Outcome = (generation: UInt64, result: Result<RawUsagePayload, Error>)
    public typealias ConditionalOutcome = (generation: UInt64, result: Result<UsageFetchResult, Error>)
    private let provider: any UsageDataProvider
    private var generation: UInt64
    private var flight: (options: UsageQueryOptions, previousDigest: String?, task: Task<UsageFetchResult, Error>)?

    public init(provider: any UsageDataProvider, initialGeneration: UInt64 = 0) {
        self.provider = provider
        generation = initialGeneration
    }
    /// Stop work owned by a provider that has been replaced in Settings.
    public func cancel() {
        flight?.task.cancel()
        flight = nil
    }
    public func refresh(options: UsageQueryOptions) async -> Outcome {
        let outcome = await refreshIfChanged(options: options, previousDigest: nil)
        return (outcome.generation, outcome.result.flatMap { result in
            guard case .updated(let payload, _) = result else { return .failure(UnexpectedUnchanged()) }
            return .success(payload)
        })
    }

    private struct UnexpectedUnchanged: Error {}

    public func refreshIfChanged(options: UsageQueryOptions, previousDigest: String?) async -> ConditionalOutcome {
        if let flight, flight.options == options, flight.previousDigest == previousDigest {
            let stamp = generation
            return (stamp, await flight.task.result)
        }
        flight?.task.cancel()
        generation += 1
        let stamp = generation
        let task = Task {
            let payload = try await provider.fetchRawPayloadIfChanged(options: options, previousDigest: previousDigest)
            try Task.checkCancellation()
            return payload
        }
        flight = (options, previousDigest, task)
        let result = await task.result
        if stamp == generation { flight = nil }
        return (stamp, result)
    }
}
