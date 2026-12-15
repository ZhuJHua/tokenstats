import Foundation

public struct PricingCatalog: Codable, Equatable, Sendable {
    public let schemaVersion: Int
    public let syncedAt: Date
    public let modelCount: Int
    public let litellmETag: String?
    public let modelsDevETag: String?
    public let litellmEntries: [String: ModelPricingEntry]
    public let modelsDevEntries: [String: ModelPricingEntry]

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
