import Foundation

public struct PricingCatalogMeta: Codable, Equatable, Sendable {
    public let schemaVersion: Int
    public let syncedAt: Date
    public let modelCount: Int
    public let hasAllSources: Bool
    public let litellmETag: String?
    public let modelsDevETag: String?
}

public struct PricingCatalog: Codable, Equatable, Sendable {
    public let schemaVersion: Int
    public let syncedAt: Date
    public let modelCount: Int
    public let litellmETag: String?
    public let modelsDevETag: String?
    public let litellmEntries: [String: ModelPricingEntry]
    public let modelsDevEntries: [String: ModelPricingEntry]

    public var meta: PricingCatalogMeta {
        PricingCatalogMeta(schemaVersion: schemaVersion, syncedAt: syncedAt, modelCount: modelCount,
                           hasAllSources: !litellmEntries.isEmpty && !modelsDevEntries.isEmpty,
                           litellmETag: litellmETag, modelsDevETag: modelsDevETag)
    }

    static func canonicalCount(liteLLM: [String: ModelPricingEntry], modelsDev: [String: ModelPricingEntry]) -> Int {
        // models.dev also generates bare lookup aliases for its provider-qualified IDs.
        Set(liteLLM.keys).union(modelsDev.keys.filter { $0.contains("/") }).count
    }

    func validated() -> PricingCatalog? {
        guard schemaVersion == 1 else { return nil }
        let count = Self.canonicalCount(liteLLM: litellmEntries, modelsDev: modelsDevEntries)
        // Earlier v1 files counted lookup aliases and could contain one-sided prices.
        guard modelCount == count || modelCount == Set(litellmEntries.keys).union(modelsDevEntries.keys).count
        else { return nil }
        func complete(_ entry: ModelPricingEntry) -> Bool {
            entry.inputCostPerToken != nil && entry.outputCostPerToken != nil
        }
        if modelCount == count, litellmEntries.values.allSatisfy(complete),
           modelsDevEntries.values.allSatisfy(complete) { return self }

        let lite = litellmEntries.filter { complete($0.value) }
        let models = modelsDevEntries.filter { complete($0.value) }
        guard !lite.isEmpty || !models.isEmpty else { return nil }
        // Fetch changed sources in full next time so aliases can be rebuilt from the original data.
        return PricingCatalog(
            schemaVersion: schemaVersion, syncedAt: syncedAt,
            modelCount: Self.canonicalCount(liteLLM: lite, modelsDev: models),
            litellmETag: lite.count == litellmEntries.count ? litellmETag : nil,
            modelsDevETag: models.count == modelsDevEntries.count ? modelsDevETag : nil,
            litellmEntries: lite, modelsDevEntries: models)
    }

    static let directProviders = [
        "anthropic", "openai", "google", "gemini", "deepseek", "xai", "mistral",
        "moonshotai", "zhipuai", "minimax", "alibaba", "cohere", "perplexity"
    ]

    public func pricing(for modelName: String) -> ModelPricingEntry? {
        func lookup(_ key: String) -> ModelPricingEntry? {
            let primary = litellmEntries[key]
            if primary?.hasPrice == true { return primary }
            return modelsDevEntries[key] ?? primary
        }
        if let exact = lookup(modelName) { return exact }
        var key = modelName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let match = lookup(key) { return match }
        while let slash = key.firstIndex(of: "/") {
            key = String(key[key.index(after: slash)...])
            if let match = lookup(key) { return match }
        }
        for provider in Self.directProviders {
            if let match = lookup("\(provider)/\(key)") { return match }
        }
        return nil
    }
}
