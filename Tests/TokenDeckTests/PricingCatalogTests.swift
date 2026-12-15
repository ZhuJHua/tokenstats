import XCTest
@testable import TokenDeckCore

private let liteFixture = #"""
{
  "sample_spec":{"input_cost_per_token":1},
  "junk":{"input_cost_per_token":true},
  "noPrice":{"max_input_tokens":100},
  "priced":{"output_cost_per_token":0.0001},
  "Google/Only":{"input_cost_per_token":0.0003},
  "Alpha":{
    "input_cost_per_token":0.000002, "output_cost_per_token":0.000008,
    "cache_creation_input_token_cost":0.000003, "cache_creation_input_token_cost_above_1hr":0.000004,
    "input_cost_per_token_cache_hit":0.000001, "max_input_tokens":250000.0,
    "input_cost_per_token_above_200k_tokens":0.000005, "output_cost_per_token_above_200k_tokens":0.000009,
    "cache_creation_input_token_cost_above_200k_tokens":0.000006,
    "cache_read_input_token_cost_above_200k_tokens":0.000007
  }
}
"""#

private let modelsFixture = #"""
{
  "openrouter":{"models":{"Beta":{"cost":{"input":99}}, "free":{"cost":{"input":0}}}},
  "xxapi":{"models":{"Beta":{"cost":{"input":0,"output":0}}, "free":{"cost":{"input":6}}}},
  "anthropic":{"models":{
    "Beta":{"cost":{"input":2,"output":8,"cache_read":1,"cache_write":3,
                     "context_over_200k":{"input":4,"output":10,"cache_read":2,"cache_write":5}},
            "limit":{"input":300000,"context":400000}},
    "gamma":{"cost":{"input":5,"tiers":[{"tier":{"type":"context","size":100000},"input":1},
              {"tier":{"type":"context","size":200000},"input":7,"output":12,"cache_read":3,"cache_write":8}]},
             "limit":{"context":500000}}
  }}
}
"""#

private func response(_ request: URLRequest, _ body: String, _ tag: String, status: Int = 200) -> (Data, HTTPURLResponse) {
    (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil,
                                    headerFields: ["ETag": tag])!)
}

private func fixtureStore(_ url: URL) -> PricingCatalogStore {
    PricingCatalogStore(storageURL: url) { request in
        XCTAssertEqual(request.timeoutInterval, 15)
        XCTAssertEqual(request.value(forHTTPHeaderField: "Accept-Encoding"), "gzip, deflate")
        let lite = request.url?.host == "raw.githubusercontent.com"
        let tag = lite ? "L1" : "M1"
        if let prior = request.value(forHTTPHeaderField: "If-None-Match") {
            XCTAssertEqual(prior, tag)
            return response(request, "", tag, status: 304)
        }
        return response(request, lite ? liteFixture : modelsFixture, tag)
    }
}

@MainActor final class PricingCatalogTests: XCTestCase {
    func testLiteLLM() throws {
        let entries = try PricingParser.liteLLM(Data(liteFixture.utf8))
        XCTAssertEqual(Set(entries.keys), ["alpha", "priced", "google/only"])
        XCTAssertEqual(entries["alpha"], ModelPricingEntry(
            inputCostPerToken: 2e-6, outputCostPerToken: 8e-6,
            cacheCreationInputTokenCost: 3e-6, cacheCreationInputTokenCostAbove1hr: 4e-6,
            cacheReadInputTokenCost: 1e-6, inputCostPerTokenAbove200kTokens: 5e-6,
            outputCostPerTokenAbove200kTokens: 9e-6, cacheCreationInputTokenCostAbove200kTokens: 6e-6,
            cacheReadInputTokenCostAbove200kTokens: 7e-6, maxInputTokens: 250000))
    }

    func testModelsDevUnitsAndPrecedence() throws {
        let entries = try PricingParser.modelsDev(Data(modelsFixture.utf8))
        XCTAssertEqual(entries["beta"], entries["anthropic/beta"])
        XCTAssertEqual(entries["beta"], ModelPricingEntry(
            inputCostPerToken: 2e-6, outputCostPerToken: 8e-6, cacheCreationInputTokenCost: 3e-6,
            cacheReadInputTokenCost: 1e-6, inputCostPerTokenAbove200kTokens: 4e-6,
            outputCostPerTokenAbove200kTokens: 10e-6, cacheCreationInputTokenCostAbove200kTokens: 5e-6,
            cacheReadInputTokenCostAbove200kTokens: 2e-6, maxInputTokens: 300000))
        XCTAssertEqual(entries["openrouter/beta"]?.inputCostPerToken, 99e-6)
        XCTAssertEqual(entries["xxapi/beta"]?.inputCostPerToken, 0)
        XCTAssertEqual(entries["free"]?.inputCostPerToken, 6e-6)
        XCTAssertEqual(entries["gamma"]?.maxInputTokens, 500000)
        XCTAssertEqual(entries["gamma"]?.inputCostPerTokenAbove200kTokens, 7e-6)
        XCTAssertEqual(entries["gamma"]?.outputCostPerTokenAbove200kTokens, 12e-6)
        XCTAssertEqual(entries["gamma"]?.cacheReadInputTokenCostAbove200kTokens, 3e-6)
        XCTAssertEqual(entries["gamma"]?.cacheCreationInputTokenCostAbove200kTokens, 8e-6)
    }

    func testReloadLookupAndConditionalRequests() async throws {
        let dir = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appending(path: "nested/catalog.json")
        let catalog = try await fixtureStore(url).refresh()
        let reloaded = await PricingCatalogStore(storageURL: url).load()
        XCTAssertEqual(reloaded, catalog)
        XCTAssertEqual(catalog.modelCount, 12)
        XCTAssertEqual(catalog.pricing(for: "openrouter/beta")?.inputCostPerToken, 99e-6)
        XCTAssertEqual(catalog.pricing(for: "  ALPHA ")?.inputCostPerToken, 2e-6)
        XCTAssertEqual(catalog.pricing(for: "openrouter/anthropic/alpha")?.inputCostPerToken, 2e-6)
        XCTAssertEqual(catalog.pricing(for: "only")?.inputCostPerToken, 3e-4)
        XCTAssertNil(catalog.pricing(for: "no-such-id"))

        let store = PricingCatalogStore(storageURL: url) { request in
            let tag = request.value(forHTTPHeaderField: "If-None-Match")
            if request.url?.host == "raw.githubusercontent.com" {
                XCTAssertEqual(tag, "L1")
                return response(request, "", "L1", status: 304)
            }
            if tag == "M2" { return response(request, "", "M2", status: 304) }
            XCTAssertEqual(tag, "M1")
            return response(request, #"{"openai":{"models":{"new":{"cost":{"input":42}}}}}"#, "M2")
        }
        let mixed = try await store.refresh()
        XCTAssertEqual(mixed.litellmEntries, catalog.litellmEntries)
        XCTAssertNil(mixed.pricing(for: "beta"))
        XCTAssertEqual(mixed.pricing(for: "new")?.inputCostPerToken, 42e-6)
        let both = try await store.refresh()
        XCTAssertEqual(both.litellmEntries, mixed.litellmEntries)
        XCTAssertEqual(both.modelsDevEntries, mixed.modelsDevEntries)
        XCTAssertEqual(both.modelsDevETag, "M2")
        XCTAssertEqual(both.litellmETag, "L1")
    }

    func testFailedRefreshPreservesCatalog() async throws {
        let dir = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appending(path: "catalog")
        try Data("bad".utf8).write(to: url)
        let corrupt = await fixtureStore(url).load()
        XCTAssertNil(corrupt)
        let original = try await fixtureStore(url).refresh()
        let bytes = try Data(contentsOf: url)
        for status in [503, 200, -1] {
            let store = PricingCatalogStore(storageURL: url) { request in
                if request.url?.host == "models.dev" { return response(request, modelsFixture, "M2") }
                if status == -1 { throw URLError(.timedOut) }
                return response(request, "bad", "L2", status: status)
            }
            do { _ = try await store.refresh(); XCTFail("Expected refresh failure") }
            catch let error as PricingCatalogError { XCTAssertTrue(error.localizedDescription.contains("LiteLLM")) }
            let cached = await store.load()
            XCTAssertEqual(cached, original)
            XCTAssertEqual(try Data(contentsOf: url), bytes)
        }
    }

    func testUserConfigurationWins() throws {
        let dir = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let urls = CCUsageConfigMerger.configURLs(
            environment: ["CLAUDE_CONFIG_DIR": "/one:/two", "XDG_CONFIG_HOME": "/config"], home: dir)
        XCTAssertEqual(urls.map(\.path), ["/one/ccusage.json", "/two/ccusage.json", "/config/claude/ccusage.json",
                                         dir.path + "/.claude/ccusage.json"])
        let bad = dir.appending(path: "bad")
        try Data("[]".utf8).write(to: bad)
        let user = dir.appending(path: "user")
        let source = #"""
        {"$schema":"example","commands":{"daily":{"json":true}},
         "defaults":{"offline":true,"pricingOverrides":{"alpha":{"inputCostPerToken":7}}}}
        """#
        try Data(source.utf8).write(to: user)
        let output = dir.appending(path: "cache/merged")
        let merger = CCUsageConfigMerger(mergedConfigURL: output, userConfigURLs: [bad, user])
        try merger.write(overrides: ["alpha": .init(outputCostPerToken: 1), "beta": .init(inputCostPerToken: 2)])
        let config = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: output)) as? [String: Any])
        XCTAssertEqual(config["$schema"] as? String, "example")
        XCTAssertEqual(config["commands"] as? [String: [String: Bool]], ["daily": ["json": true]])
        XCTAssertNil(config["pricingOverrides"])
        let defaults = try XCTUnwrap(config["defaults"] as? [String: Any])
        XCTAssertEqual(defaults["offline"] as? Bool, true)
        XCTAssertEqual(defaults["pricingOverrides"] as? [String: [String: Double]],
                       ["alpha": ["inputCostPerToken": 7], "beta": ["inputCostPerToken": 2]])
        XCTAssertEqual(try String(contentsOf: user, encoding: .utf8), source)
    }

    func testDeltaRetryWarmPassHiddenCostsAndInvalidation() async throws {
        let dir = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = fixtureStore(dir.appending(path: "catalog"))
        _ = try await store.refresh()
        let cli = try script(#"""
        cd "$(dirname "$0")" || exit 1
        echo "$*" >> calls
        tokens='"inputTokens":1,"outputTokens":0,"cacheCreationTokens":0,"cacheReadTokens":0'
        totals="$tokens,\"totalTokens\":1"
        case "$*" in
          *--config*)
            echo "{\"totals\":{$totals,\"totalCost\":5}}";;
          *)
            row="$totals,\"period\":\"2026-01-01\",\"agent\":\"claude\""
            echo "{\"totals\":{$totals,\"unpricedModels\":[\"Alpha\",\"unknown\"]},
                   \"session\":[{$row,\"modelBreakdowns\":[
                     {$tokens,\"modelName\":\"beta\",\"missingPricing\":true},
                     {$tokens,\"modelName\":\"priced\",\"missingPricing\":false}]}]}";;
        esac
        """#, in: dir)
        let config = dir.appending(path: "merged config.json")
        let provider = CCUsageCLIProvider(mode: .customPath(cli.path), pricingStore: store,
                                          mergedConfigURL: config, userConfigURLs: [])
        func calls() throws -> [Substring] {
            try String(contentsOf: dir.appending(path: "calls"), encoding: .utf8).split(separator: "\n")
        }
        let result = try await provider.fetchRawPayload(options: .init())
        XCTAssertEqual(result.unified.totals.totalCost, 5)
        XCTAssertEqual(result.instances?.totals.totalCost, 5)
        let first = try calls()
        XCTAssertEqual(first.count, 4)
        XCTAssertTrue(first.allSatisfy { $0.contains("--offline") })
        XCTAssertTrue(first.prefix(2).allSatisfy { !$0.contains("--config") })
        XCTAssertTrue(first.suffix(2).allSatisfy { $0.hasSuffix("--config " + config.path) })
        typealias Config = [String: [String: [String: ModelPricingEntry]]]
        let json = try JSONDecoder().decode(Config.self, from: Data(contentsOf: config))
        let delta = try XCTUnwrap(json["defaults"]?["pricingOverrides"])
        XCTAssertEqual(Set(delta.keys), ["Alpha", "beta"])
        XCTAssertEqual(delta["Alpha"]?.inputCostPerToken, 2e-6)

        var options = UsageQueryOptions()
        options.includeProjects = false
        _ = try await provider.fetchRawPayload(options: options)
        XCTAssertEqual(try calls().count, 5)
        XCTAssertTrue(try XCTUnwrap(calls().last).hasSuffix("--config " + config.path))
        options.costMode = .hide
        _ = try await provider.fetchRawPayload(options: options)
        XCTAssertEqual(try calls().count, 6)
        XCTAssertFalse(try XCTUnwrap(calls().last).contains("--config"))

        _ = try await store.refresh()
        options.costMode = .auto
        _ = try await provider.fetchRawPayload(options: options)
        let final = try calls()
        XCTAssertEqual(final.count, 8)
        XCTAssertFalse(final.dropLast().last?.contains("--config") ?? true)
        XCTAssertTrue(try XCTUnwrap(final.last).hasSuffix("--config " + config.path))
    }
}
