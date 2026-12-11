import Foundation

public enum AppLanguage: String, CaseIterable, Codable, Sendable, Identifiable {
    case system, zhHans, en
    public var id: Self { self }
    public var resolvedCode: String {
        switch self {
        case .system: Locale.preferredLanguages.first?.lowercased().hasPrefix("zh") == true ? "zh-Hans" : "en"
        case .zhHans: "zh-Hans"
        case .en: "en"
        }
    }
    public func title(locale: Locale) -> String {
        switch self {
        case .system: L10n.string("Follow System", locale: locale)
        case .zhHans: L10n.string("language.zhHans", locale: locale)
        case .en: L10n.string("language.en", locale: locale)
        }
    }
    public var effectiveLocale: Locale { Locale(identifier: resolvedCode) }
}
