import Foundation

private final class BundleAnchor: NSObject {}

public enum L10n {
    public static let resourceBundle: Bundle = {
        let main = Bundle.main
        let anchor = Bundle(for: BundleAnchor.self)
        let name = "TokenStats_TokenStatsCore.bundle"
        for directory in [main.resourceURL, main.bundleURL].compactMap({ $0 }) {
            if let bundle = Bundle(url: directory.appendingPathComponent(name)) { return bundle }
        }
        let parent = anchor.bundleURL.deletingLastPathComponent()
        for directory in [anchor.bundleURL, parent, parent.deletingLastPathComponent()] {
            if let bundle = Bundle(url: directory.appendingPathComponent(name)) { return bundle }
        }
        if main.path(forResource: "en", ofType: "lproj") != nil { return main }
        if anchor.path(forResource: "en", ofType: "lproj") != nil { return anchor }
        return main
    }()
    private static let languages: [String: Bundle] = ["en", "zh-Hans"].reduce(into: [:]) { result, code in
        // SwiftPM may normalize language directory names to lowercase.
        for name in [code, code.lowercased()] {
            if let url = resourceBundle.url(forResource: name, withExtension: "lproj"),
                let bundle = Bundle(url: url)
            {
                result[code] = bundle
                break
            }
        }
    }
    public static func bundle(for locale: Locale) -> Bundle {
        languages[locale.identifier.lowercased().hasPrefix("zh") ? "zh-Hans" : "en"] ?? resourceBundle
    }
    public static func string(_ key: String, locale: Locale) -> String {
        bundle(for: locale).localizedString(forKey: key, value: key, table: nil)
    }
    public static func format(_ key: String, locale: Locale, _ args: CVarArg...) -> String {
        String(format: string(key, locale: locale), locale: locale, arguments: args)
    }
    public static func modelDisplayName(_ name: String, locale: Locale) -> String {
        name == "Other" ? string("Other", locale: locale) : name
    }
    public static func agentSummary(count: Int, singleName: String?, locale: Locale) -> String {
        if count == 0 { return string("No agents detected", locale: locale) }
        if count == 1 { return singleName ?? string("1 agent", locale: locale) }
        return format("%d agents", locale: locale, count)
    }
}
