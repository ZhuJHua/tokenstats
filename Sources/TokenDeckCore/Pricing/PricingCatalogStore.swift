import Foundation

public enum PricingCatalogError: LocalizedError {
    case request(String, String)
    case invalidData(String)
    case storage(String)

    public func summary(locale: Locale) -> String {
        switch self {
        case .request(let source, _): L10n.format("Could not reach %@", locale: locale, source)
        case .invalidData(let source): L10n.format("Invalid pricing data from %@", locale: locale, source)
        case .storage: L10n.string("Could not save pricing data", locale: locale)
        }
    }

    public var errorDescription: String? {
        switch self {
        case .request(let source, let detail): "\(source) request failed (\(detail))"
        case .invalidData(let source): "Invalid pricing data from \(source)"
        case .storage(let detail): "Could not save pricing data (\(detail))"
        }
    }
}

public actor PricingCatalogStore {
    public typealias FetchData = @Sendable (URLRequest) async throws -> (Data, HTTPURLResponse)
    private let storageURL: URL
    private let fetchData: FetchData
    private var cached: PricingCatalog?
    private var inFlightRefresh: Task<PricingCatalog, Error>?

    public init(storageURL: URL = URL.applicationSupportDirectory.appending(path: "TokenDeck/pricing_catalog_v1.json"),
                fetchData: @escaping FetchData = { request in
                    let (data, response) = try await URLSession.shared.data(for: request)
                    guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
                    return (data, http)
                }) {
        self.storageURL = storageURL
        self.fetchData = fetchData
    }

    public func load() -> PricingCatalog? {
        if let cached { return cached }
        guard let data = try? Data(contentsOf: storageURL),
              let decoded = try? JSONDecoder().decode(PricingCatalog.self, from: data),
              let catalog = decoded.validated()
        else { return nil }
        cached = catalog
        return catalog
    }

    public func refresh() async throws -> PricingCatalog {
        try Task.checkCancellation()
        let task: Task<PricingCatalog, Error>
        if let existing = inFlightRefresh {
            task = existing
        } else {
            task = Task {
                defer { inFlightRefresh = nil }
                return try await refreshCatalog()
            }
            inFlightRefresh = task
        }
        // Cancellation of one waiter must not cancel another waiter's refresh.
        let result = await task.result
        try Task.checkCancellation()
        return try result.get()
    }

    private func refreshCatalog() async throws -> PricingCatalog {
        let previous = load()
        async let lite = download(
            "LiteLLM", url: URL(string: "https://raw.githubusercontent.com/BerriAI/litellm/main/model_prices_and_context_window.json")!,
            etag: previous?.litellmETag, entries: previous?.litellmEntries, parse: PricingParser.liteLLM)
        async let models = download(
            "models.dev", url: URL(string: "https://models.dev/api.json")!,
            etag: previous?.modelsDevETag, entries: previous?.modelsDevEntries, parse: PricingParser.modelsDev)
        let (liteResult, modelsResult) = await (lite, models)
        try Task.checkCancellation()
        if case .failure(let error) = liteResult, case .failure = modelsResult { throw error }
        let a: Source = (try? liteResult.get()) ?? (previous?.litellmEntries ?? [:], previous?.litellmETag)
        let b: Source = (try? modelsResult.get()) ?? (previous?.modelsDevEntries ?? [:], previous?.modelsDevETag)
        guard !a.entries.isEmpty || !b.entries.isEmpty else { throw PricingCatalogError.invalidData("LiteLLM / models.dev") }
        let catalog = PricingCatalog(
            schemaVersion: 1, syncedAt: Date(),
            modelCount: PricingCatalog.canonicalCount(liteLLM: a.entries, modelsDev: b.entries),
            litellmETag: a.etag, modelsDevETag: b.etag, litellmEntries: a.entries, modelsDevEntries: b.entries)
        do {
            try FileManager.default.createDirectory(at: storageURL.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try JSONEncoder().encode(catalog).write(to: storageURL, options: .atomic)
        } catch { throw PricingCatalogError.storage(error.localizedDescription) }
        cached = catalog
        return catalog
    }

    private typealias Entries = [String: ModelPricingEntry]

    private typealias Source = (entries: Entries, etag: String?)

    private nonisolated func download(
        _ source: String, url: URL, etag: String?, entries: Entries?,
        parse: @Sendable (Data) throws -> Entries
    ) async -> Result<Source, PricingCatalogError> {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
        request.setValue("gzip, deflate", forHTTPHeaderField: "Accept-Encoding")
        request.setValue(etag, forHTTPHeaderField: "If-None-Match")
        let data: Data
        let response: HTTPURLResponse
        do { (data, response) = try await fetchData(request) }
        catch { return .failure(.request(source, error.localizedDescription)) }
        let updatedTag = response.value(forHTTPHeaderField: "ETag")
        switch response.statusCode {
        case 304:
            guard let entries, !entries.isEmpty else { return .failure(.invalidData(source)) }
            return .success((entries, updatedTag ?? etag))
        case 200:
            guard let parsed = try? parse(data), !parsed.isEmpty else { return .failure(.invalidData(source)) }
            return .success((parsed, updatedTag))
        default:
            return .failure(.request(source, "HTTP \(response.statusCode)"))
        }
    }
}
