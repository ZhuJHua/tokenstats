import Foundation
import TokenDeckCore

extension Locale {
    func money(_ value: Double?) -> String { value.map { TDFormat.currency($0, locale: self) } ?? "—" }
    func text(_ key: String) -> String { L10n.string(key, locale: self) }
    func format(_ key: String, _ arguments: CVarArg...) -> String {
        String(format: text(key), locale: self, arguments: arguments)
    }
}
