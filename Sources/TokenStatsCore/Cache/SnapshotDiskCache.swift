import Foundation

public actor SnapshotDiskCache {
    public struct Entry: Codable, Sendable {
        public let schemaVersion: Int
        public let generation: UInt64
        public let savedAt: Date
        public let payload: RawUsagePayload
        public let contentDigest: String?
    }
    public let file: URL
    private var lastGeneration: UInt64?
    public init(directory: URL = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("TokenStats")) {
        file = directory.appendingPathComponent("snapshot_cache_v1.json")
    }
    public func load() -> Entry? {
        guard let data = try? Data(contentsOf: file) else { return nil }
        let decoded = autoreleasepool { try? JSONDecoder().decode(Entry.self, from: data) }
        guard let entry = decoded, entry.schemaVersion == 1 else {
            try? FileManager.default.removeItem(at: file)
            return nil
        }
        lastGeneration = max(lastGeneration ?? 0, entry.generation)
        return entry
    }
    @discardableResult public func write(_ payload: RawUsagePayload, generation: UInt64, contentDigest: String? = nil) throws -> Bool {
        if lastGeneration == nil { _ = load() }
        guard generation >= lastGeneration ?? 0 else { return false }
        let entry = Entry(schemaVersion: 1, generation: generation, savedAt: Date(), payload: payload, contentDigest: contentDigest)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try autoreleasepool { try JSONEncoder().encode(entry).write(to: file, options: .atomic) }
        lastGeneration = generation
        return true
    }
}
