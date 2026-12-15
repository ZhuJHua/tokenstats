import Foundation

public enum CCUsageExecutableMode: Hashable, Codable, Sendable {
    case bundled, autoDetect, customPath(String), bunx, npx
}
public enum CCUsageCLIStatus: Equatable, Sendable {
    case ready(command: ResolvedCommand, version: String)
    case missing
    case error(command: ResolvedCommand?, diagnostic: String)
}
public enum CCUsageError: Error, Equatable, Sendable {
    case notInstalled, timeout, cancelled, outputLimitExceeded
    case nonZeroExit(code: Int32, stderr: String)
    case invalidJSON(context: String), launchFailed(String)
}
public struct ResolvedCommand: Equatable, Sendable {
    public let executableURL: URL
    public let prefixArguments: [String]
    public let displayName: String
    public let isPackageRunner: Bool
    public let isBundled: Bool

    public init(executableURL: URL, prefixArguments: [String] = [], displayName: String, isPackageRunner: Bool = false,
                isBundled: Bool = false) {
        self.executableURL = executableURL
        self.prefixArguments = prefixArguments
        self.displayName = displayName
        self.isPackageRunner = isPackageRunner
        self.isBundled = isBundled
    }
}
