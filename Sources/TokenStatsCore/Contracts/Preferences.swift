import Foundation

package enum Appearance: String, CaseIterable, Codable {
    case system = "System"
    case light = "Light"
    case dark = "Dark"
}

package struct Preferences: Codable, Equatable {
    package var interval = 60, offline = true, cost: CostMode = .auto
    package var menuLabel: MenuBarLabelStyle = .todayCost, showMenu = true, hideDock = false,
        appearance: Appearance = .system, budget = 30.0
    package var language: AppLanguage = .system
    package init() {}
    package init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        language = try values.decodeIfPresent(AppLanguage.self, forKey: .language) ?? language
        interval = try values.decodeIfPresent(Int.self, forKey: .interval) ?? interval
        offline = try values.decodeIfPresent(Bool.self, forKey: .offline) ?? offline
        cost = try values.decodeIfPresent(CostMode.self, forKey: .cost) ?? cost
        menuLabel = try values.decodeIfPresent(MenuBarLabelStyle.self, forKey: .menuLabel) ?? menuLabel
        showMenu = try values.decodeIfPresent(Bool.self, forKey: .showMenu) ?? showMenu
        hideDock = try values.decodeIfPresent(Bool.self, forKey: .hideDock) ?? hideDock
        appearance = try values.decodeIfPresent(Appearance.self, forKey: .appearance) ?? appearance
        budget = try values.decodeIfPresent(Double.self, forKey: .budget) ?? budget
    }
}
