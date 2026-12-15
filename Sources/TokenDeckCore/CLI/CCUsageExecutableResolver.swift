import Foundation

public actor CCUsageExecutableResolver {
    private let directVersionTimeout: TimeInterval
    private let versionRunner: CCUsageProcessRunner
    private let home: URL
    private let bundledExecutableURL: URL?
    private let isExecutable: @Sendable (String) -> Bool
    private let shellProbe: @Sendable (String) async -> String?
    private var probes: [String: Task<String?, Never>] = [:]

    public init(home: URL = FileManager.default.homeDirectoryForCurrentUser,
                directVersionTimeout: TimeInterval = 5, versionRunner: CCUsageProcessRunner = .init(),
                isExecutable: @escaping @Sendable (String) -> Bool = { path in
                    var directory: ObjCBool = false
                    return FileManager.default.fileExists(atPath: path, isDirectory: &directory) && !directory.boolValue && FileManager.default.isExecutableFile(atPath: path)
                }, shellProbe: (@Sendable (String) async -> String?)? = nil,
                bundledExecutableURL: URL? = Bundle.main.url(forAuxiliaryExecutable: "ccusage")) {
        self.bundledExecutableURL = bundledExecutableURL
        self.directVersionTimeout = directVersionTimeout
        self.versionRunner = versionRunner
        self.home = home
        self.isExecutable = isExecutable
        self.shellProbe = shellProbe ?? { name in
            let shell = ResolvedCommand(executableURL: URL(fileURLWithPath: "/bin/zsh"), prefixArguments: [], displayName: "zsh", isPackageRunner: false)
            // Only fixed resolver names reach command -v. Pass the name as a positional argument.
            let data = try? await CCUsageProcessRunner().run(shell, arguments: ["-lc", "command -v -- \"$1\"", "zsh", name], timeout: 2)
            return data.flatMap { String(decoding: $0, as: UTF8.self).split(separator: "\n").last.map(String.init) }
        }
    }

    private func find(_ name: String) async -> String? {
        let dirs = ["/opt/homebrew/bin", "/usr/local/bin"] + [".bun/bin", ".npm-global/bin", ".volta/bin", ".local/bin", ".nix-profile/bin"].map { home.appendingPathComponent($0).path }
        if let path = dirs.lazy.map({ "\($0)/\(name)" }).first(where: isExecutable) { return path }
        while !Task.isCancelled {
            let probe = probes[name] ?? Task { await shellProbe(name) }
            probes[name] = probe
            let path = await withTaskCancellationHandler { await probe.value } onCancel: { probe.cancel() }
            if probe.isCancelled {
                if probes[name] == probe { probes[name] = nil }
                continue  // An uncancelled caller sharing this probe retries detection.
            }
            guard let path, path.hasPrefix("/"), isExecutable(path) else { return nil }
            return path
        }
        return nil
    }

    public func resolve(_ mode: CCUsageExecutableMode = .bundled, allowPackageRunners: Bool = false) async throws -> ResolvedCommand {
        let names: [String]
        switch mode {
        case .customPath(let path):
            guard path.hasPrefix("/"), isExecutable(path) else { throw CCUsageError.notInstalled }
            return .init(executableURL: URL(fileURLWithPath: path), prefixArguments: [], displayName: path, isPackageRunner: false)
        case .bundled:
            if let url = bundledExecutableURL {
                guard isExecutable(url.path) else { throw CCUsageError.notInstalled }
                return .init(executableURL: url, displayName: "ccusage", isBundled: true)
            }
            fallthrough
        case .autoDetect: names = allowPackageRunners ? ["ccusage", "bunx", "npx"] : ["ccusage"]
        case .bunx: names = ["bunx"]
        case .npx: names = ["npx"]
        }
        for name in names {
            try Task.checkCancellation()
            if let path = await find(name) {
                let prefix = name == "bunx" ? ["ccusage"] : name == "npx" ? ["-y", "ccusage"] : []
                return .init(executableURL: URL(fileURLWithPath: path), prefixArguments: prefix,
                             displayName: ([name] + prefix).joined(separator: " "), isPackageRunner: !prefix.isEmpty)
            }
        }
        throw CCUsageError.notInstalled
    }

    public func probeVersion(_ command: ResolvedCommand) async throws -> String {
        let timeout = command.isPackageRunner ? versionRunner.packageTimeout : directVersionTimeout
        let data = try await versionRunner.run(command, arguments: ["--version"], timeout: timeout)
        let text = String(decoding: data, as: UTF8.self)
        guard let range = text.range(of: #"\b\d+\.\d+\.\d+(?:[-+][\w.-]+)?\b"#, options: .regularExpression) else {
            throw CCUsageError.launchFailed("Unrecognized version: \(text.prefix(128))")
        }
        return String(text[range])
    }
}
