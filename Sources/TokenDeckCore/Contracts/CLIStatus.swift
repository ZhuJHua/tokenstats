import Foundation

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
    public let isBundled: Bool

    public init(executableURL: URL, prefixArguments: [String] = [], displayName: String, isBundled: Bool = false) {
        self.executableURL = executableURL
        self.prefixArguments = prefixArguments
        self.displayName = displayName
        self.isBundled = isBundled
    }
}
