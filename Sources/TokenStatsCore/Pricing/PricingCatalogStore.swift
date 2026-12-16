import Foundation

public enum PricingCatalogError: LocalizedError, Equatable {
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

public struct PricingRefreshResult: Equatable, Sendable {
    public let catalog: PricingCatalog
    public var meta: PricingCatalogMeta { catalog.meta }
    public let warning: PricingCatalogError?
    /// At least one source returned a validated HTTP 200 payload.
    public let didUpdate: Bool
}

public actor PricingCatalogStore {
    public typealias FetchData = @Sendable (URLRequest) async throws -> (Data, HTTPURLResponse)
    private let storageURL: URL
    private let fetchData: FetchData
    private let metaStorageURL: URL
    private var inFlightRefresh: Task<PricingRefreshResult, Error>?

    public init(storageURL: URL = URL.applicationSupportDirectory.appending(path: "TokenStats/pricing_catalog_v1.json"),
                fetchData: @escaping FetchData = { request in
                    let (data, response) = try await URLSession.shared.data(for: request)
                    guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
                    return (data, http)
                }) {
        let metaName = storageURL.lastPathComponent == "pricing_catalog_v1.json"
            ? "pricing_catalog_meta_v1.json" : storageURL.deletingPathExtension().lastPathComponent + "_meta.json"
        metaStorageURL = storageURL.deletingLastPathComponent().appending(path: metaName)
        self.storageURL = storageURL
        self.fetchData = fetchData
    }

    public func load() -> PricingCatalog? {
        autoreleasepool {
            guard let data = try? Data(contentsOf: storageURL),
                  let catalog = try? JSONDecoder().decode(PricingCatalog.self, from: data) else { return nil }
            return catalog.validated()
        }
    }

    public func loadMeta() -> PricingCatalogMeta? {
        guard FileManager.default.fileExists(atPath: storageURL.path) else { return nil }
        if let data = try? Data(contentsOf: metaStorageURL),
           let meta = try? JSONDecoder().decode(PricingCatalogMeta.self, from: data), meta.schemaVersion == 1 {
            return meta
        }
        guard let meta = load()?.meta else { return nil }
        try? writeMeta(meta)
        return meta
    }

    private func writeMeta(_ meta: PricingCatalogMeta) throws {
        try JSONEncoder().encode(meta).write(to: metaStorageURL, options: .atomic)
    }

    private func invalidateMeta() throws {
        var isDirectory: ObjCBool = false
        if FileManager.default.fileExists(atPath: metaStorageURL.path, isDirectory: &isDirectory),
           !isDirectory.boolValue {
            try FileManager.default.removeItem(at: metaStorageURL)
        }
    }

    /// A nil result means the catalog could not be read. Only a successful lookup can establish a miss.
    public func lookupOverrides(for modelNames: Set<String>) -> [String: ModelPricingEntry]? {
        guard !modelNames.isEmpty else { return [:] }
        return autoreleasepool {
            guard let catalog = load() else {
                try? invalidateMeta()
                return nil
            }
            var matches: [String: ModelPricingEntry] = [:]
            for name in modelNames { matches[name] = catalog.pricing(for: name) }
            return matches
        }
    }

    public func refresh() async throws -> PricingCatalog {
        try await refreshDetailed().catalog
    }

    public func refreshDetailed() async throws -> PricingRefreshResult {
        try Task.checkCancellation()
        let task: Task<PricingRefreshResult, Error>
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

    private func refreshCatalog() async throws -> PricingRefreshResult {
        let previous = load()
        async let lite = download(
            "LiteLLM", url: URL(string: "https://raw.githubusercontent.com/BerriAI/litellm/main/model_prices_and_context_window.json")!,
            etag: previous?.litellmETag, entries: previous?.litellmEntries, parse: PricingParser.liteLLM)
        async let models = download(
            "models.dev", url: URL(string: "https://models.dev/api.json")!,
            etag: previous?.modelsDevETag, entries: previous?.modelsDevEntries, parse: PricingParser.modelsDev)
        let (liteResult, modelsResult) = await (lite, models)
        try Task.checkCancellation()
        let liteSource: Source
        let modelsSource: Source
        let warning: PricingCatalogError?
        switch (liteResult, modelsResult) {
        case (.failure(let error), .failure):
            throw error
        case (.failure(let error), .success(let models)):
            liteSource = (previous?.litellmEntries ?? [:], previous?.litellmETag, false)
            modelsSource = models
            warning = error
        case (.success(let lite), .failure(let error)):
            liteSource = lite
            modelsSource = (previous?.modelsDevEntries ?? [:], previous?.modelsDevETag, false)
            warning = error
        case (.success(let lite), .success(let models)):
            liteSource = lite
            modelsSource = models
            warning = nil
        }

        let didUpdate = liteSource.updated || modelsSource.updated
        // A single 304 cannot confirm that the entire cached catalog is current.
        if !didUpdate, let warning, let previous {
            return PricingRefreshResult(catalog: previous, warning: warning, didUpdate: false)
        }

        let catalog = PricingCatalog(
            schemaVersion: 1, syncedAt: Date(),
            modelCount: PricingCatalog.canonicalCount(liteLLM: liteSource.entries, modelsDev: modelsSource.entries),
            litellmETag: liteSource.etag, modelsDevETag: modelsSource.etag,
            litellmEntries: liteSource.entries, modelsDevEntries: modelsSource.entries)
        do {
            try FileManager.default.createDirectory(at: storageURL.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            // A crash between commits must leave a missing (rebuildable) sidecar, never a stale one.
            try invalidateMeta()
            try autoreleasepool { try JSONEncoder().encode(catalog).write(to: storageURL, options: .atomic) }
            try? writeMeta(catalog.meta)
        } catch { throw PricingCatalogError.storage(error.localizedDescription) }
        return PricingRefreshResult(catalog: catalog, warning: warning, didUpdate: didUpdate)
    }

    private typealias Entries = [String: ModelPricingEntry]

    private typealias Source = (entries: Entries, etag: String?, updated: Bool)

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
            return .success((entries, updatedTag ?? etag, false))
        case 200:
            guard let parsed = try? parse(data), !parsed.isEmpty else { return .failure(.invalidData(source)) }
            return .success((parsed, updatedTag, true))
        default:
            return .failure(.request(source, "HTTP \(response.statusCode)"))
        }
    }
}
