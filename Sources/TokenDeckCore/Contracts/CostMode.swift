import Foundation

public enum CostMode: String, Codable, CaseIterable, Sendable { case auto, calculate, display, hide }

public enum MenuBarLabelStyle: String, CaseIterable, Codable, Sendable {
    case todayCost = "Today Cost"
    case iconOnly = "Icon Only"

    public init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer().decode(String.self)
        switch value {
        case Self.iconOnly.rawValue, "iconOnly", "icon":
            self = .iconOnly
        default:
            // Maps "Today Cost", "todayCost", "cost", and legacy block-based styles
            // ("Cost & block", "5h Block %", "blockPercent", "block", "both") to .todayCost.
            self = .todayCost
        }
    }
}
