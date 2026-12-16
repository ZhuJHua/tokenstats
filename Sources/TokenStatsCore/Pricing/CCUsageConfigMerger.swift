import Foundation

enum PricingOverrideMatcher {
    static func matches(overrideKey: String, modelName: String) -> Bool {
        let key = overrideKey.lowercased()
        let model = modelName.lowercased()
        return model == key || model.hasSuffix("/" + key)
    }

    static func conflicts(_ userKey: String, with candidate: String) -> Bool {
        matches(overrideKey: userKey, modelName: candidate) || matches(overrideKey: candidate, modelName: userKey)
    }
}

public struct CCUsageConfigMerger: Sendable {
    public let mergedConfigURL: URL
    private let userConfigURLs: [URL]

    public init(mergedConfigURL: URL? = nil, userConfigURLs: [URL]? = nil) {
        self.mergedConfigURL = mergedConfigURL ?? URL.cachesDirectory.appending(path: "TokenStats/merged_ccusage_config.json")
        self.userConfigURLs = userConfigURLs ?? Self.configURLs()
    }

    static func configURLs(environment: [String: String] = ProcessInfo.processInfo.environment,
                           home: URL = FileManager.default.homeDirectoryForCurrentUser,
                           currentDirectory: URL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)) -> [URL] {
        let local = currentDirectory.appending(path: ".ccusage/ccusage.json")
        var directories: [URL] = []
        for segment in (environment["CLAUDE_CONFIG_DIR"] ?? "").split(separator: ",") {
            let path = segment.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !path.isEmpty else { continue }
            let expanded = path == "~" || path.hasPrefix("~/") ? home.path + path.dropFirst() : path
            var directory = URL(fileURLWithPath: expanded, isDirectory: true, relativeTo: currentDirectory)
                .standardizedFileURL
            if directory.lastPathComponent == "projects" { directory.deleteLastPathComponent() }
            directories.append(directory)
        }
        if directories.isEmpty {
            let xdg = environment["XDG_CONFIG_HOME"] ?? ""
            let config = xdg.isEmpty ? home.appending(path: ".config") : URL(fileURLWithPath: xdg)
            directories = [config.appending(path: "claude"), home.appending(path: ".claude")]
        }
        return [local] + directories.map { $0.appending(path: "ccusage.json") }
    }

    public func write(overrides: [String: ModelPricingEntry]) throws {
        _ = try writeAndReturnPrices(overrides: overrides)
    }

    // Sign the actual merged prices, including user overrides that take precedence.
    func writeAndReturnPrices(overrides: [String: ModelPricingEntry]) throws -> Data {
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
        let userKeys = prices.keys
        for (name, entry) in overrides {
            guard !userKeys.contains(where: { PricingOverrideMatcher.conflicts($0, with: name) }) else { continue }
            prices[name] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(entry))
        }
        defaults["pricingOverrides"] = prices
        config["defaults"] = defaults
        try FileManager.default.createDirectory(at: mergedConfigURL.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try JSONSerialization.data(withJSONObject: config).write(to: mergedConfigURL, options: .atomic)
        return try JSONSerialization.data(withJSONObject: prices, options: .sortedKeys)
    }
}
