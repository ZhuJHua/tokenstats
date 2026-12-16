import Foundation

public enum CostMode: String, Codable, CaseIterable, Sendable { case auto, calculate, display, hide }

public enum MenuBarLabelStyle: String, CaseIterable, Identifiable, Codable, Sendable {
    case iconOnly = "Icon Only"
    case todayCost = "Today Cost"
    case todayTokens = "Today Tokens"
    case cacheHit = "Cache Hit Rate"
    case costAndTokens = "Cost & Tokens"
    case tokensAndCache = "Tokens & Cache Hit"
    case costAndCache = "Cost & Cache Hit"

    public var id: Self { self }
    public var usesCost: Bool { self == .todayCost || self == .costAndTokens || self == .costAndCache }

    public var localizationKey: String {
        switch self {
        case .iconOnly: "Icon only"
        case .todayCost: "Today's cost"
        case .todayTokens: "Today's tokens"
        case .cacheHit: "Cache hit rate"
        case .costAndTokens: "Cost & tokens"
        case .tokensAndCache: "Tokens & cache hit"
        case .costAndCache: "Cost & cache hit"
        }
    }

    public init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer().decode(String.self)
        switch value {
        case "iconOnly", "icon": self = .iconOnly
        case "todayCost", "cost": self = .todayCost
        case "todayTokens": self = .todayTokens
        case "cacheHit": self = .cacheHit
        case "costAndTokens": self = .costAndTokens
        case "tokensAndCache": self = .tokensAndCache
        case "costAndCache": self = .costAndCache
        // Legacy block styles and unknown values retain the default cost label.
        default: self = Self(rawValue: value) ?? .todayCost
        }
    }
}
