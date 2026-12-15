import Foundation

public struct CCUsageConfigMerger: Sendable {
    public let mergedConfigURL: URL
    private let userConfigURLs: [URL]

    public init(mergedConfigURL: URL? = nil, userConfigURLs: [URL]? = nil) {
        self.mergedConfigURL = mergedConfigURL ?? URL.cachesDirectory.appending(path: "TokenDeck/merged_ccusage_config.json")
        self.userConfigURLs = userConfigURLs ?? Self.configURLs()
    }

    static func configURLs(environment: [String: String] = ProcessInfo.processInfo.environment,
                           home: URL = FileManager.default.homeDirectoryForCurrentUser) -> [URL] {
        var directories = (environment["CLAUDE_CONFIG_DIR"] ?? "").split(separator: ":").map {
            URL(fileURLWithPath: (String($0) as NSString).expandingTildeInPath)
        }
        let xdg = environment["XDG_CONFIG_HOME"] ?? ""
        let config = xdg.isEmpty ? home.appending(path: ".config") : URL(fileURLWithPath: xdg)
        directories += [config.appending(path: "claude"), home.appending(path: ".claude")]
        return directories.map { $0.appending(path: "ccusage.json") }
    }

    public func write(overrides: [String: ModelPricingEntry]) throws {
        typealias Object = [String: Any]
        var config: Object = [:]
        for url in userConfigURLs {
            guard let data = try? Data(contentsOf: url),
                  let object = try? JSONSerialization.jsonObject(with: data) as? Object else { continue }
            config = object
            break
        }
        var defaults = config["defaults"] as? Object ?? [:]
        var prices = defaults["pricingOverrides"] as? Object ?? [:]
        for (name, entry) in overrides where prices[name] == nil {
            prices[name] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(entry))
        }
        defaults["pricingOverrides"] = prices
        config["defaults"] = defaults
        try FileManager.default.createDirectory(at: mergedConfigURL.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try JSONSerialization.data(withJSONObject: config).write(to: mergedConfigURL, options: .atomic)
    }
}
