import Foundation

public actor CCUsageExecutableResolver {
    private let directVersionTimeout: TimeInterval
    private let versionRunner: CCUsageProcessRunner
    private let home: URL
    private let bundledExecutableURL: URL?
    private let isExecutable: @Sendable (String) -> Bool
    private let shellProbe: @Sendable (String) async -> String?
    private let currentDirectory: URL
    private let isAppBundle: Bool
    private var loginProbe: Task<String?, Never>?

    public init(home: URL = FileManager.default.homeDirectoryForCurrentUser,
                currentDirectory: URL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath),
                directVersionTimeout: TimeInterval = 5, versionRunner: CCUsageProcessRunner = .init(),
                isExecutable: @escaping @Sendable (String) -> Bool = { path in
                    var directory: ObjCBool = false
                    return FileManager.default.fileExists(atPath: path, isDirectory: &directory) && !directory.boolValue && FileManager.default.isExecutableFile(atPath: path)
                }, shellProbe: (@Sendable (String) async -> String?)? = nil,
                bundledExecutableURL: URL? = Bundle.main.url(forAuxiliaryExecutable: "ccusage"),
                isAppBundle: Bool = Bundle.main.bundleURL.pathExtension == "app") {
        self.currentDirectory = currentDirectory
        self.isAppBundle = isAppBundle
        self.bundledExecutableURL = bundledExecutableURL
        self.directVersionTimeout = directVersionTimeout
        self.versionRunner = versionRunner
        self.home = home
        self.isExecutable = isExecutable
        self.shellProbe = shellProbe ?? { name in
            let shell = ResolvedCommand(executableURL: URL(fileURLWithPath: "/bin/zsh"), displayName: "zsh")
            // Only fixed resolver names reach command -v. Pass the name as a positional argument.
            let data = try? await CCUsageProcessRunner().run(shell, arguments: ["-lc", "command -v -- \"$1\"", "zsh", name], timeout: 2)
            return data.flatMap { String(decoding: $0, as: UTF8.self).split(separator: "\n").last.map(String.init) }
        }
    }

    public func resolve() async throws -> ResolvedCommand {
        if let url = bundledExecutableURL {
            guard isExecutable(url.path) else { throw CCUsageError.notInstalled }
            return .init(executableURL: url, displayName: "ccusage", isBundled: true)
        }
        guard !isAppBundle else { throw CCUsageError.notInstalled }
        try Task.checkCancellation()
        if let url = vendoredExecutable() {
            return .init(executableURL: url, displayName: "ccusage")
        }
        guard let path = await findLocalExecutable() else { throw CCUsageError.notInstalled }
        return .init(executableURL: URL(fileURLWithPath: path), displayName: "ccusage")
    }

    private func vendoredExecutable() -> URL? {
        let vendor = currentDirectory.appending(path: "build/vendor")
        guard let entries = try? FileManager.default.contentsOfDirectory(atPath: vendor.path) else { return nil }
        let versions = entries.filter { $0.hasPrefix("ccusage-") }
            .sorted { $0.compare($1, options: .numeric) == .orderedDescending }
        for version in versions {
            let directory = vendor.appending(path: version)
            guard (try? directory.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else { continue }
            let candidate = directory.appending(path: "ccusage")
            if isExecutable(candidate.path) { return candidate }
        }
        return nil
    }

    private func findLocalExecutable() async -> String? {
        let dirs = ["/opt/homebrew/bin", "/usr/local/bin"] +
            [".bun/bin", ".npm-global/bin", ".volta/bin", ".local/bin", ".nix-profile/bin"].map { home.appending(path: $0).path }
        if let path = dirs.lazy.map({ $0 + "/ccusage" }).first(where: isExecutable) { return path }
        while !Task.isCancelled {
            let probe = loginProbe ?? Task { [shellProbe] in await shellProbe("ccusage") }
            loginProbe = probe
            let path = await withTaskCancellationHandler { await probe.value } onCancel: { probe.cancel() }
            if probe.isCancelled {
                if loginProbe == probe { loginProbe = nil }
                continue  // An uncancelled caller sharing this probe retries detection.
            }
            guard let path, path.hasPrefix("/"), isExecutable(path) else { return nil }
            return path
        }
        return nil
    }

    public func probeVersion(_ command: ResolvedCommand) async throws -> String {
        let data = try await versionRunner.run(command, arguments: ["--version"], timeout: directVersionTimeout)
        let text = String(decoding: data, as: UTF8.self)
        guard let range = text.range(of: #"\b\d+\.\d+\.\d+(?:[-+][\w.-]+)?\b"#, options: .regularExpression) else {
            throw CCUsageError.launchFailed("Unrecognized version: \(text.prefix(128))")
        }
        return String(text[range])
    }
}
