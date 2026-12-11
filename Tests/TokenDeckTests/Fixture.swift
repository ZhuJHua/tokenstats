import Foundation
import XCTest
@testable import TokenDeckCore

func fixtureURL(_ name: String) throws -> URL {
    try XCTUnwrap(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))
}
func decoded<T: Decodable>(_ name: String) throws -> T {
    try JSONDecoder().decode(T.self, from: Data(contentsOf: fixtureURL(name)))
}
let fixedNow = Date(timeIntervalSince1970: 1_796_965_200) // 2026-12-11 05:00 UTC
func fixturePayload() throws -> RawUsagePayload {
    try .init(unified: decoded("unified_by_agent_breakdown"), blocks: decoded("blocks_token_limit_max"),
              instances: decoded("claude_daily_instances"), fetchedAt: fixedNow)
}
func temporaryDirectory() throws -> URL {
    let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: path, withIntermediateDirectories: true)
    return path
}
func script(_ source: String, in directory: URL) throws -> URL {
    let url = directory.appendingPathComponent("stub")
    try Data(("#!/bin/sh\n" + source).utf8).write(to: url)
    try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path)
    return url
}
