import Foundation

public actor RefreshCoordinator {
    public typealias Outcome = (generation: UInt64, result: Result<RawUsagePayload, Error>)
    private let provider: any UsageDataProvider
    private var generation: UInt64
    private var flight: (options: UsageQueryOptions, task: Task<RawUsagePayload, Error>)?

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
        if let flight, flight.options == options {
            let stamp = generation
            return (stamp, await flight.task.result)
        }
        flight?.task.cancel()
        generation += 1
        let stamp = generation
        let task = Task {
            let payload = try await provider.fetchRawPayload(options: options)
            try Task.checkCancellation()
            return payload
        }
        flight = (options, task)
        let result = await task.result
        if stamp == generation { flight = nil }
        return (stamp, result)
    }
}
