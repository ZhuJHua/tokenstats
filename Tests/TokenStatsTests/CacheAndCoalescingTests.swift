import CoreServices
import XCTest
@testable import TokenStatsCore

@MainActor final class CacheAndCoalescingTests: XCTestCase {
    func testWatcherFiltersLogsAndMissingRootAncestors() {
        let file = UInt32(kFSEventStreamEventFlagItemIsFile)
        let directory = UInt32(kFSEventStreamEventFlagItemIsDir)
        let scan = UInt32(kFSEventStreamEventFlagMustScanSubDirs)
        func triggers(_ path: String, _ flags: UInt32, exists: Bool = false) -> Bool {
            LogDirectoryWatcher.shouldTrigger(path: path, flags: flags,
                                               roots: ["~/.gemini/tmp", "~/.claude/projects"]) { root in
                XCTAssertEqual(root, "~/.gemini/tmp")
                return exists
            }
        }
        XCTAssertFalse(triggers("~/.gemini/antigravity/cache/log.json", file))
        XCTAssertFalse(triggers("~/.gemini/antigravity", scan, exists: true))
        XCTAssertTrue(triggers("~/.gemini/tmp/chat/session.json", file))
        XCTAssertTrue(triggers("~/.claude/projects/foo/bar.jsonl", file))
        XCTAssertTrue(triggers("~/.claude/projects/foo/bar.JSONL", file))
        XCTAssertFalse(triggers("~/.claude/projects/foo/.DS_Store", file))
        XCTAssertFalse(triggers("~/.claude/projects/foo/memory/note.md", file | scan))
        XCTAssertFalse(triggers("~/.gemini", scan))
        XCTAssertTrue(triggers("~/.gemini", directory, exists: true))
        XCTAssertTrue(triggers("~/.gemini/tmp", scan))
        XCTAssertTrue(triggers("~/.gemini/tmp/chat", directory | file))
    }

    func testDroppedEventsTriggerRegardlessOfPath() {
        for drop in [kFSEventStreamEventFlagUserDropped, kFSEventStreamEventFlagKernelDropped] {
            let flags = UInt32(kFSEventStreamEventFlagMustScanSubDirs | drop)
            XCTAssertTrue(LogDirectoryWatcher.shouldTrigger(path: "/", flags: flags, roots: ["/home/.gemini/tmp"]) { _ in
                XCTFail("A stream-wide drop should bypass path filtering")
                return false
            })
        }
    }

    func testAtomicRoundtripAndGeneration() async throws {
        let dir = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let cache = SnapshotDiskCache(directory: dir), payload = try fixturePayload()
        let written = try await cache.write(payload, generation: 9, contentDigest: "digest")
        XCTAssertTrue(written)
        let reopened = SnapshotDiskCache(directory: dir)
        let stale = try await reopened.write(payload, generation: 8)
        XCTAssertFalse(stale)
        let entry = await reopened.load()
        XCTAssertEqual(entry?.payload, payload)
        XCTAssertEqual(entry?.generation, 9)
        XCTAssertEqual(entry?.contentDigest, "digest")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.path), ["snapshot_cache_v1.json"])
    }
    func testCorruptAndWrongVersionRemoved() async throws {
        let dir = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let cache = SnapshotDiskCache(directory: dir)
        try await cache.write(fixturePayload(), generation: 1)
        let file = await cache.file
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        json["schemaVersion"] = 2
        for data in [try JSONSerialization.data(withJSONObject: json), Data("{".utf8)] {
            try data.write(to: file)
            let result = await cache.load()
            XCTAssertNil(result)
            XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
        }
    }
    func testLegacyCacheWithRemovedBlockFieldsDecodesCleanly() async throws {
        let dir = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let cache = SnapshotDiskCache(directory: dir), payload = try fixturePayload()
        try await cache.write(payload, generation: 3)
        let file = await cache.file
        var root = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        XCTAssertNil(root["contentDigest"])
        var rawPayload = try XCTUnwrap(root["payload"] as? [String: Any])
        rawPayload["blocks"] = ["blocks": []]
        var options = try XCTUnwrap(rawPayload["options"] as? [String: Any])
        options["tokenLimit"] = ["max": [String: Any]()]
        rawPayload["options"] = options
        root["payload"] = rawPayload
        try JSONSerialization.data(withJSONObject: root).write(to: file)
        let loaded = await SnapshotDiskCache(directory: dir).load()
        XCTAssertEqual(loaded?.generation, 3)
        XCTAssertNil(loaded?.contentDigest)
        XCTAssertEqual(loaded?.payload, payload)
    }
    func testSingleFlightAndReplacement() async throws {
        actor Calls {
            var count = 0
            func record() { count += 1 }
        }
        let calls = Calls(), payload = try fixturePayload()
        let provider = MockUsageProvider { options in
            await calls.record()
            try await Task.sleep(for: .milliseconds(100))
            var p = payload
            p.options = options
            return p
        }
        let coordinator = RefreshCoordinator(provider: provider, initialGeneration: 7)
        async let first = coordinator.refresh(options: .init())
        async let duplicate = coordinator.refresh(options: .init())
        let pair = await (first, duplicate)
        XCTAssertEqual(pair.0.generation, 8)
        XCTAssertEqual(pair.1.generation, 8)
        let firstCount = await calls.count
        XCTAssertEqual(firstCount, 1)
        async let old = coordinator.refresh(options: .init())
        while await calls.count < 2 { await Task.yield() }
        var options = UsageQueryOptions()
        options.costMode = .hide
        let latest = await coordinator.refresh(options: options)
        let cancelled = await old
        XCTAssertThrowsError(try cancelled.result.get())
        XCTAssertEqual(cancelled.generation, 9)
        XCTAssertEqual(latest.generation, 10)
        XCTAssertEqual(try latest.result.get().options, options)
        async let replacedProvider = coordinator.refresh(options: options)
        while await calls.count < 4 { await Task.yield() }
        await coordinator.cancel()
        let stopped = await replacedProvider
        XCTAssertThrowsError(try stopped.result.get())
    }
    func testConditionalFlightRequiresMatchingDigest() async throws {
        actor Calls {
            var count = 0
            func record() { count += 1 }
        }
        let calls = Calls(), payload = try fixturePayload()
        let coordinator = RefreshCoordinator(provider: MockUsageProvider { _ in
            await calls.record()
            try await Task.sleep(for: .milliseconds(100))
            return payload
        })
        async let old = coordinator.refreshIfChanged(options: .init(), previousDigest: "old")
        while await calls.count == 0 { await Task.yield() }
        async let a = coordinator.refreshIfChanged(options: .init(), previousDigest: "new")
        async let b = coordinator.refreshIfChanged(options: .init(), previousDigest: "new")
        let (cancelled, first, duplicate) = await (old, a, b)
        XCTAssertThrowsError(try cancelled.result.get())
        XCTAssertEqual(first.generation, 2)
        XCTAssertEqual(duplicate.generation, 2)
        XCTAssertEqual(try first.result.get(), .updated(payload, contentDigest: nil))
        let count = await calls.count
        XCTAssertEqual(count, 2)
    }

    func testVirtualClockDebounceAndMaximumWait() {
        var scheduler = DebounceScheduler()
        XCTAssertEqual(scheduler.event(at: 0), 2)
        XCTAssertEqual(scheduler.event(at: 1), 3)
        XCTAssertFalse(scheduler.fire(at: 2))
        XCTAssertTrue(scheduler.fire(at: 3))
        for tick in 5...20 { XCTAssertEqual(scheduler.event(at: Double(tick)), Double(min(tick + 2, 20))) }
        XCTAssertTrue(scheduler.fire(at: 20))
        XCTAssertFalse(scheduler.fire(at: 21))
        XCTAssertEqual(scheduler.event(at: 21), 23)
    }
}
