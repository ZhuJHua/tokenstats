import Foundation
import CoreServices

/// Monotonic seconds supplied by the caller make both the clock and timer virtual in tests.
public struct DebounceScheduler: Sendable {
    public private(set) var deadline: TimeInterval?
    private var first: TimeInterval?
    public init() {}
    public mutating func event(at time: TimeInterval) -> TimeInterval {
        let start = first ?? time
        first = start
        let next = min(time + 2, start + 15)
        deadline = next
        return next
    }
    public mutating func fire(at time: TimeInterval) -> Bool {
        guard let deadline, time >= deadline else { return false }
        self = .init()
        return true
    }
}

// All mutable stream/timer state belongs to queue. FSEvents retains Context until invalidation.
public final class LogDirectoryWatcher: @unchecked Sendable {
    private final class Context {
        weak var owner: LogDirectoryWatcher?
        init(_ owner: LogDirectoryWatcher) { self.owner = owner }
    }
    private let queue = DispatchQueue(label: "TokenStats.LogDirectoryWatcher")
    private let key = DispatchSpecificKey<Bool>()
    private let roots: [String]
    private let changed: @Sendable () -> Void
    private var stream: FSEventStreamRef?
    private var timer: DispatchSourceTimer?
    private var debounce = DebounceScheduler()

    public init(roots: [URL]? = nil, onChange: @escaping @Sendable () -> Void) {
        let home = FileManager.default.homeDirectoryForCurrentUser
        self.roots = (roots ?? [".claude/projects", ".config/claude/projects", ".codex/sessions", ".gemini/tmp"].map { home.appendingPathComponent($0) }).map { $0.standardizedFileURL.path }
        changed = onChange
        queue.setSpecific(key: key, value: true)
    }
    private func synchronized<T>(_ body: () -> T) -> T {
        DispatchQueue.getSpecific(key: key) == true ? body() : queue.sync(execute: body)
    }
    @discardableResult public func start() -> Bool {
        synchronized {
            if stream != nil { return true }
            // Observe the nearest existing parent to notice roots created after launch.
            let paths = Set(roots.map { root in
                var path = URL(fileURLWithPath: root)
                while path.path != "/" && !FileManager.default.fileExists(atPath: path.path) { path.deleteLastPathComponent() }
                return path.path
            })
            guard !paths.isEmpty else { return false }
            let box = Context(self)
            var context = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(box).toOpaque(), retain: { ptr in
                guard let ptr else { return nil }
                return UnsafeRawPointer(Unmanaged<Context>.fromOpaque(ptr).retain().toOpaque())
            }, release: { ptr in if let ptr { Unmanaged<Context>.fromOpaque(ptr).release() } }, copyDescription: nil)
            let callback: FSEventStreamCallback = { _, info, count, paths, flags, _ in
                guard let info, let owner = Unmanaged<Context>.fromOpaque(info).takeUnretainedValue().owner else { return }
                let names = paths.assumingMemoryBound(to: UnsafePointer<CChar>.self)
                for i in 0..<count {
                    let path = String(cString: names[i]).trimmingSuffixSlash
                    if LogDirectoryWatcher.shouldTrigger(path: path, flags: flags[i], roots: owner.roots,
                                                         fileExists: FileManager.default.fileExists(atPath:)) {
                        owner.schedule()
                        break
                    }
                }
            }
            let created = withExtendedLifetime(box) {
                FSEventStreamCreate(nil, callback, &context, Array(paths) as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.25, UInt32(kFSEventStreamCreateFlagFileEvents))
            }
            guard let created else { return false }
            FSEventStreamSetDispatchQueue(created, queue)
            guard FSEventStreamStart(created) else {
                FSEventStreamInvalidate(created)
                FSEventStreamRelease(created)
                return false
            }
            stream = created
            let source = DispatchSource.makeTimerSource(queue: queue)
            source.setEventHandler { [weak self] in
                guard let self, self.debounce.fire(at: ProcessInfo.processInfo.systemUptime) else { return }
                self.changed()
            }
            timer = source
            source.resume()
            return true
        }
    }
    package static func shouldTrigger(path: String, flags: FSEventStreamEventFlags, roots: [String],
                                      fileExists: (String) -> Bool) -> Bool {
        // Drops affect the whole stream and can arrive with "/" as the event path.
        if flags & UInt32(kFSEventStreamEventFlagUserDropped | kFSEventStreamEventFlagKernelDropped) != 0 {
            return true
        }
        for root in roots {
            if path == root || path.hasPrefix(root + "/") {
                guard flags & UInt32(kFSEventStreamEventFlagItemIsFile) != 0,
                      flags & UInt32(kFSEventStreamEventFlagItemIsDir) == 0 else { return true }
                let suffix = path.suffix(6).lowercased()
                return suffix.hasSuffix(".jsonl") || suffix.hasSuffix(".json")
            }
            if root.hasPrefix(path + "/"), fileExists(root) { return true }
        }
        return false
    }

    private func schedule() {
        let now = ProcessInfo.processInfo.systemUptime
        if debounce.fire(at: now) {
            changed()
            guard stream != nil else { return }
        }
        let next = debounce.event(at: now)
        timer?.schedule(deadline: .now() + max(0, next - now))
    }
    public func stop() {
        synchronized {
            timer?.cancel()
            timer = nil
            debounce = .init()
            guard let stream else { return }
            FSEventStreamStop(stream)
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
            self.stream = nil
        }
    }
    deinit { stop() }
}

private extension String {
    var trimmingSuffixSlash: String { hasSuffix("/") && count > 1 ? String(dropLast()) : self }
}
