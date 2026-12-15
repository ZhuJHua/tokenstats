import Foundation

enum PricingParser {
    private typealias Object = [String: Any]

    // Ignore malformed individual entries in these heterogeneous provider catalogs.
    private static func number(_ value: Any?) -> Double? {
        guard let n = value as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(),
              n.doubleValue.isFinite, n.doubleValue >= 0 else { return nil }
        return n.doubleValue
    }

    private static func tokenLimit(_ value: Any?) -> Int? {
        guard let n = number(value), n > 0 else { return nil }
        return Int(exactly: n)
    }

    static func liteLLM(_ data: Data) throws -> [String: ModelPricingEntry] {
        let root = try JSONSerialization.jsonObject(with: data) as? Object ?? [:]
        var entries = [String: ModelPricingEntry]()
        for (key, value) in root where key != "sample_spec" && !key.isEmpty {
            guard let row = value as? Object else { continue }
            func cost(_ field: String) -> Double? { number(row[field]) }
            let input = cost("input_cost_per_token")
            let output = cost("output_cost_per_token")
            guard input != nil && output != nil else { continue }
            entries[key.lowercased()] = ModelPricingEntry(
                inputCostPerToken: input, outputCostPerToken: output,
                cacheCreationInputTokenCost: cost("cache_creation_input_token_cost"),
                cacheCreationInputTokenCostAbove1hr: cost("cache_creation_input_token_cost_above_1hr"),
                cacheReadInputTokenCost: cost("cache_read_input_token_cost") ?? cost("input_cost_per_token_cache_hit"),
                inputCostPerTokenAbove200kTokens: cost("input_cost_per_token_above_200k_tokens"),
                outputCostPerTokenAbove200kTokens: cost("output_cost_per_token_above_200k_tokens"),
                cacheCreationInputTokenCostAbove200kTokens: cost("cache_creation_input_token_cost_above_200k_tokens"),
                cacheReadInputTokenCostAbove200kTokens: cost("cache_read_input_token_cost_above_200k_tokens"),
                maxInputTokens: tokenLimit(row["max_input_tokens"]))
        }
        return entries
    }

    static func modelsDev(_ data: Data) throws -> [String: ModelPricingEntry] {
        let root = try JSONSerialization.jsonObject(with: data) as? Object ?? [:]
        var qualified = [String: ModelPricingEntry]()
        var bare = [String: ModelPricingEntry]()
        // First-party providers win ties. Sort resellers for stable results across launches.
        let direct = PricingCatalog.directProviders
        for provider in direct + root.keys.filter({ !direct.contains($0) }).sorted() {
            guard let source = root[provider] as? Object, let models = source["models"] as? Object else { continue }
            for (id, value) in models where !id.isEmpty {
                guard let model = value as? Object, let cost = model["cost"] as? Object,
                      let entry = modelsDevEntry(cost, limit: model["limit"] as? Object) else { continue }
                let key = id.lowercased()
                qualified["\(provider.lowercased())/\(key)"] = entry
                if bare[key] == nil || (bare[key]?.hasPrice == false && entry.hasPrice) {
                    bare[key] = entry
                }
            }
        }
        return qualified.merging(bare) { exact, alias in exact.hasPrice ? exact : alias }
    }

    private static func modelsDevEntry(_ cost: Object, limit: Object?) -> ModelPricingEntry? {
        let tiers = cost["tiers"] as? [Object]
        let context = cost["context_over_200k"] as? Object ?? tiers?.first {
            guard let tier = $0["tier"] as? Object else { return false }
            return tier["type"] as? String == "context" && number(tier["size"]) == 200_000
        }
        func perToken(_ value: Any?) -> Double? { number(value).map { $0 / 1_000_000 } }
        let input = perToken(cost["input"])
        let output = perToken(cost["output"])
        guard input != nil && output != nil else { return nil }
        return ModelPricingEntry(
            inputCostPerToken: input, outputCostPerToken: output,
            cacheCreationInputTokenCost: perToken(cost["cache_write"]),
            cacheReadInputTokenCost: perToken(cost["cache_read"]),
            inputCostPerTokenAbove200kTokens: perToken(context?["input"]),
            outputCostPerTokenAbove200kTokens: perToken(context?["output"]),
            cacheCreationInputTokenCostAbove200kTokens: perToken(context?["cache_write"]),
            cacheReadInputTokenCostAbove200kTokens: perToken(context?["cache_read"]),
            maxInputTokens: tokenLimit(limit?["input"]) ?? tokenLimit(limit?["context"]))
    }
}
