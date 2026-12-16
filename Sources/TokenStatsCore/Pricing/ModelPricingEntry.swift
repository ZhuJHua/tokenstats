import Foundation

/// ccusage's PricingOverride schema. Costs are USD per token.
public struct ModelPricingEntry: Codable, Equatable, Sendable {
    public var inputCostPerToken: Double?
    public var outputCostPerToken: Double?
    public var cacheCreationInputTokenCost: Double?
    public var cacheCreationInputTokenCostAbove1hr: Double?
    public var cacheReadInputTokenCost: Double?
    public var inputCostPerTokenAbove200kTokens: Double?
    public var outputCostPerTokenAbove200kTokens: Double?
    public var cacheCreationInputTokenCostAbove200kTokens: Double?
    public var cacheReadInputTokenCostAbove200kTokens: Double?
    public var maxInputTokens: Int?

    var hasPrice: Bool {
        (inputCostPerToken ?? 0) > 0 || (outputCostPerToken ?? 0) > 0
    }
}
