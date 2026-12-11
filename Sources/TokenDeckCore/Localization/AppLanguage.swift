import Foundation

public enum AppLanguage: String, CaseIterable, Codable, Sendable, Identifiable {
    case system, zhHans, en
    public var id: Self { self }
    public static func resolveSystemCode(preferredLanguages: [String] = Locale.preferredLanguages) -> String {
        Bundle.preferredLocalizations(from: ["en", "zh-Hans"], forPreferences: preferredLanguages).first ?? "en"
    }
    public var resolvedCode: String {
        switch self {
        case .system: Self.resolveSystemCode()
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
