import XCTest
@testable import TokenStatsCore

private let liteFixture = #"""
{
  "sample_spec":{"input_cost_per_token":1,"output_cost_per_token":1},
  "junk":{"input_cost_per_token":true,"output_cost_per_token":2},
  "noPrice":{"max_input_tokens":100},
  "beta":{"input_cost_per_token":999},
  "outputOnly":{"output_cost_per_token":42},
  "priced":{"input_cost_per_token":0,"output_cost_per_token":0.0001},
  "gpt-5":{"input_cost_per_token":0.000002,"output_cost_per_token":0.000004},
  "Google/Only":{"input_cost_per_token":0.0003,"output_cost_per_token":0.0005},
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
  "openrouter":{"models":{"Beta":{"cost":{"input":99,"output":101}}, "free":{"cost":{"input":0,"output":0}}}},
  "xxapi":{"models":{"Beta":{"cost":{"input":0,"output":0}}, "free":{"cost":{"input":6,"output":9}}}},
  "anthropic":{"models":{
    "alpha":{"cost":{"output":999}},
    "inputOnly":{"cost":{"input":42}},
    "Beta":{"cost":{"input":2,"output":8,"cache_read":1,"cache_write":3,
                     "context_over_200k":{"input":4,"output":10,"cache_read":2,"cache_write":5}},
            "limit":{"input":300000,"context":400000}},
    "gamma":{"cost":{"input":5,"output":8,"tiers":[{"tier":{"type":"context","size":100000},"input":1},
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
        XCTAssertEqual(request.timeoutInterval, 30)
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
        XCTAssertEqual(Set(entries.keys), ["alpha", "priced", "gpt-5", "google/only"])
        XCTAssertEqual(entries["alpha"], ModelPricingEntry(
            inputCostPerToken: 2e-6, outputCostPerToken: 8e-6,
            cacheCreationInputTokenCost: 3e-6, cacheCreationInputTokenCostAbove1hr: 4e-6,
            cacheReadInputTokenCost: 1e-6, inputCostPerTokenAbove200kTokens: 5e-6,
            outputCostPerTokenAbove200kTokens: 9e-6, cacheCreationInputTokenCostAbove200kTokens: 6e-6,
            cacheReadInputTokenCostAbove200kTokens: 7e-6, maxInputTokens: 250000))
    }

    func testModelsDevUnitsAndPrecedence() throws {
        let entries = try PricingParser.modelsDev(Data(modelsFixture.utf8))
        XCTAssertNil(entries["alpha"])
        XCTAssertNil(entries["anthropic/alpha"])
        XCTAssertNil(entries["inputonly"])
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
        let initial = try await fixtureStore(url).refreshDetailed()
        XCTAssertTrue(initial.didUpdate)
        XCTAssertNil(initial.warning)
        let catalog = initial.catalog
        let reloaded = await PricingCatalogStore(storageURL: url).load()
        XCTAssertEqual(reloaded, catalog)
        XCTAssertEqual(catalog.modelCount, 10) // Four LiteLLM keys and six qualified models.dev IDs.
        XCTAssertEqual(catalog.pricing(for: "beta")?.inputCostPerToken, 2e-6)
        XCTAssertEqual(catalog.pricing(for: "alpha")?.outputCostPerToken, 8e-6)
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
            return response(request, #"{"openai":{"models":{"new":{"cost":{"input":42,"output":84}}}}}"#, "M2")
        }
        let change = try await store.refreshDetailed()
        XCTAssertTrue(change.didUpdate)
        XCTAssertNil(change.warning)
        let mixed = change.catalog
        XCTAssertEqual(mixed.modelCount, 5)
        XCTAssertEqual(mixed.litellmEntries, catalog.litellmEntries)
        XCTAssertNil(mixed.pricing(for: "beta"))
        XCTAssertEqual(mixed.pricing(for: "new")?.inputCostPerToken, 42e-6)
        let unchanged = try await store.refreshDetailed()
        XCTAssertFalse(unchanged.didUpdate)
        XCTAssertNil(unchanged.warning)
        let both = unchanged.catalog
        XCTAssertEqual(both.litellmEntries, mixed.litellmEntries)
        XCTAssertEqual(both.modelsDevEntries, mixed.modelsDevEntries)
        XCTAssertEqual(both.modelsDevETag, "M2")
        XCTAssertEqual(both.litellmETag, "L1")
    }

    func testLegacyCatalogKeepsCompletePricesAndRecountsAliases() async throws {
        let dir = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appending(path: "catalog")
        let complete = ModelPricingEntry(inputCostPerToken: 2e-6, outputCostPerToken: 3e-6)
        let old = PricingCatalog(
            schemaVersion: 1, syncedAt: fixedNow, modelCount: 5, litellmETag: "L1", modelsDevETag: "M1",
            litellmEntries: ["alpha": .init(inputCostPerToken: 1), "beta": complete],
            modelsDevEntries: ["alpha": complete, "openai/alpha": complete, "gamma": complete, "openai/gamma": complete])
        try JSONEncoder().encode(old).write(to: url)
        let loaded = await PricingCatalogStore(storageURL: url).load()
        XCTAssertEqual(loaded?.modelCount, 3)
        XCTAssertEqual(loaded?.syncedAt, fixedNow)
        XCTAssertEqual(loaded?.pricing(for: "alpha"), complete)
        XCTAssertEqual(loaded?.pricing(for: "beta"), complete)
        XCTAssertNil(loaded?.litellmETag)
        XCTAssertEqual(loaded?.modelsDevETag, "M1")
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

    func testColdRefreshWithEitherSourceUnavailable() async throws {
        let dir = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        for liteAvailable in [true, false] {
            let url = dir.appending(path: liteAvailable ? "lite" : "models")
            let store = PricingCatalogStore(storageURL: url) { request in
                if request.url?.host == "models.dev" {
                    return response(request, modelsFixture, "M1", status: liteAvailable ? 500 : 200)
                }
                guard liteAvailable else { throw URLError(.timedOut) }
                return response(request, liteFixture, "L1")
            }
            let catalog = try await store.refresh()
            XCTAssertEqual(catalog.litellmEntries.isEmpty, !liteAvailable)
            XCTAssertEqual(catalog.modelsDevEntries.isEmpty, liteAvailable)
            XCTAssertEqual(catalog.litellmETag, liteAvailable ? "L1" : nil)
            XCTAssertEqual(catalog.modelsDevETag, liteAvailable ? nil : "M1")
            XCTAssertNotNil(catalog.pricing(for: liteAvailable ? "alpha" : "beta"))
            let disk = await PricingCatalogStore(storageURL: url).load()
            XCTAssertEqual(disk, catalog)
        }
    }

    func testPartialColdCatalogRecoversMissingSourceOnNextLaunch() async throws {
        let dir = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appending(path: "catalog")
        let cold = PricingCatalogStore(storageURL: url) { request in
            if request.url?.host == "models.dev" { throw URLError(.timedOut) }
            return response(request, liteFixture, "L1")
        }
        let partial = try await cold.refreshDetailed()
        XCTAssertNotNil(partial.warning)
        XCTAssertTrue(partial.catalog.modelsDevEntries.isEmpty)
        let relaunched = fixtureStore(url)
        let persisted = await relaunched.load()
        XCTAssertEqual(persisted, partial.catalog)
        let recovered = try await relaunched.refreshDetailed()
        XCTAssertNil(recovered.warning)
        XCTAssertTrue(recovered.didUpdate)
        XCTAssertEqual(recovered.catalog.litellmEntries, partial.catalog.litellmEntries)
        XCTAssertFalse(recovered.catalog.litellmEntries.isEmpty)
        XCTAssertFalse(recovered.catalog.modelsDevEntries.isEmpty)
        XCTAssertEqual(recovered.catalog.modelsDevETag, "M1")
        let disk = await PricingCatalogStore(storageURL: url).load()
        XCTAssertEqual(disk, recovered.catalog)
    }

    func testNotModifiedAndTimeoutWarnWithoutAdvancingSync() async throws {
        let dir = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appending(path: "catalog")
        let original = try await fixtureStore(url).refresh()
        let bytes = try Data(contentsOf: url)
        for failedHost in ["models.dev", "raw.githubusercontent.com"] {
            let store = PricingCatalogStore(storageURL: url) { request in
                if request.url?.host == failedHost { throw URLError(.timedOut) }
                let tag = try XCTUnwrap(request.value(forHTTPHeaderField: "If-None-Match"))
                return response(request, "", tag, status: 304)
            }
            let result = try await store.refreshDetailed()
            XCTAssertFalse(result.didUpdate)
            guard case .request(let source, _) = result.warning else { return XCTFail("Missing warning") }
            XCTAssertEqual(source, failedHost == "models.dev" ? "models.dev" : "LiteLLM")
            XCTAssertEqual(result.catalog.syncedAt, original.syncedAt)
            XCTAssertEqual(result.catalog, original)
            let cached = await store.load()
            XCTAssertEqual(cached, original)
            XCTAssertEqual(try Data(contentsOf: url), bytes)
        }
    }

    func testWarmPartialRefreshPreservesFailedSourceAndTag() async throws {
        let dir = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appending(path: "catalog")
        let original = try await fixtureStore(url).refresh()
        let store = PricingCatalogStore(storageURL: url) { request in
            if request.url?.host == "models.dev" { return response(request, "", "M2", status: 500) }
            return response(request, #"{"new":{"input_cost_per_token":1,"output_cost_per_token":2}}"#, "L2")
        }
        let result = try await store.refreshDetailed()
        XCTAssertTrue(result.didUpdate)
        XCTAssertEqual(result.warning, .request("models.dev", "HTTP 500"))
        let updated = result.catalog
        XCTAssertGreaterThan(updated.syncedAt, original.syncedAt)
        XCTAssertEqual(Array(updated.litellmEntries.keys), ["new"])
        XCTAssertEqual(updated.litellmETag, "L2")
        XCTAssertEqual(updated.modelsDevEntries, original.modelsDevEntries)
        XCTAssertEqual(updated.modelsDevETag, original.modelsDevETag)
        let cached = await store.load()
        let disk = await PricingCatalogStore(storageURL: url).load()
        XCTAssertEqual(cached, updated)
        XCTAssertEqual(disk, updated)
    }

    func testConfigSearchOrderAndProjectsNormalization() {
        let cwd = URL(fileURLWithPath: "/work", isDirectory: true)
        let home = URL(fileURLWithPath: "/home/test", isDirectory: true)
        func paths(_ environment: [String: String]) -> [String] {
            CCUsageConfigMerger.configURLs(environment: environment, home: home, currentDirectory: cwd).map(\.path)
        }
        let local = "/work/.ccusage/ccusage.json"
        XCTAssertEqual(paths(["CLAUDE_CONFIG_DIR": " , /one//projects///,  , ~/two/projects/, /a:b/, ~, ",
                              "XDG_CONFIG_HOME": "/ignored"]),
                       [local, "/one/ccusage.json", "/home/test/two/ccusage.json", "/a:b/ccusage.json",
                        "/home/test/ccusage.json"])
        XCTAssertEqual(paths(["XDG_CONFIG_HOME": "/config"]),
                       [local, "/config/claude/ccusage.json", "/home/test/.claude/ccusage.json"])
        let defaults = [local, "/home/test/.config/claude/ccusage.json", "/home/test/.claude/ccusage.json"]
        XCTAssertEqual(paths([:]), defaults)
        XCTAssertEqual(paths(["CLAUDE_CONFIG_DIR": " , , "]), defaults)
    }

    func testUserConfigurationWins() throws {
        let dir = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let bad = dir.appending(path: "bad")
        try Data("[]".utf8).write(to: bad)
        let user = dir.appending(path: "user")
        let source = #"""
        {"$schema":"example","commands":{"daily":{"json":true}},
         "defaults":{"offline":true,"pricingOverrides":{"ALPHA":{"inputCostPerToken":7},
         "OpenAI/GPT-5":{"inputCostPerToken":9}}}}
        """#
        try Data(source.utf8).write(to: user)
        let output = dir.appending(path: "cache/merged")
        let merger = CCUsageConfigMerger(mergedConfigURL: output, userConfigURLs: [bad, user])
        let candidate = ModelPricingEntry(inputCostPerToken: 2, outputCostPerToken: 3)
        try merger.write(overrides: ["alpha": candidate, "anthropic/Alpha": candidate, "gpt-5": candidate,
                                     "openrouter/openai/gpt-5": candidate, "beta": candidate])
        let config = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: output)) as? [String: Any])
        XCTAssertEqual(config["$schema"] as? String, "example")
        XCTAssertEqual(config["commands"] as? [String: [String: Bool]], ["daily": ["json": true]])
        XCTAssertNil(config["pricingOverrides"])
        let defaults = try XCTUnwrap(config["defaults"] as? [String: Any])
        XCTAssertEqual(defaults["offline"] as? Bool, true)
        XCTAssertEqual(defaults["pricingOverrides"] as? [String: [String: Double]],
                       ["ALPHA": ["inputCostPerToken": 7], "OpenAI/GPT-5": ["inputCostPerToken": 9],
                        "beta": ["inputCostPerToken": 2, "outputCostPerToken": 3]])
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
        let provider = CCUsageCLIProvider(resolver: .init(bundledExecutableURL: cli), pricingStore: store,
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

extension PricingCatalogTests {
    func testPricingErrorUsesCurrentLocale() {
        let failures: [(PricingCatalogError, String, String)] = [
            (.request("LiteLLM", "timeout"), "Could not reach LiteLLM", "无法连接到 LiteLLM"),
            (.invalidData("models.dev"), "Invalid pricing data from models.dev", "models.dev 返回的价格数据无效"),
            (.storage("disk"), "Could not save pricing data", "无法保存价格数据")
        ]
        for (error, english, chinese) in failures {
            XCTAssertEqual(error.summary(locale: Locale(identifier: "en")), english)
            XCTAssertEqual(error.summary(locale: Locale(identifier: "zh-Hans")), chinese)
        }
    }

    func testConcurrentRefreshSharesBothRequestsAndCommit() async throws {
        actor Requests {
            var counts: [String: Int] = [:]
            func record(_ host: String) -> Int {
                counts[host, default: 0] += 1
                return counts[host]!
            }
        }
        let dir = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appending(path: "catalog")
        _ = try await fixtureStore(url).refresh()
        let requests = Requests()
        let store = PricingCatalogStore(storageURL: url) { request in
            let host = try XCTUnwrap(request.url?.host)
            let count = await requests.record(host)
            // A second, overlapping download would return a late 304 for the old ETag.
            if count > 1 {
                try await Task.sleep(for: .milliseconds(200))
                return response(request, "", "stale", status: 304)
            }
            try await Task.sleep(for: .milliseconds(100))
            if host == "models.dev" { return response(request, "", "M1", status: 304) }
            return response(request, #"{"updated":{"input_cost_per_token":1,"output_cost_per_token":2}}"#, "L2")
        }
        async let a = store.refresh()
        async let b = store.refresh()
        let (first, second) = try await (a, b)
        let counts = await requests.counts
        XCTAssertEqual(counts, ["models.dev": 1, "raw.githubusercontent.com": 1])
        XCTAssertEqual(first, second)
        XCTAssertEqual(first.litellmETag, "L2")
        XCTAssertEqual(first.pricing(for: "updated")?.outputCostPerToken, 2)
        let inMemory = await store.load()
        let onDisk = await PricingCatalogStore(storageURL: url).load()
        XCTAssertEqual(inMemory, first)
        XCTAssertEqual(onDisk, first)
    }
}

private struct DeltaFixture {
    let directory: URL
    let config: URL
    let provider: CCUsageCLIProvider
    let executable: URL
    var options = UsageQueryOptions()

    init(in directory: URL) async throws {
        self.directory = directory
        config = directory.appending(path: "merged.json")
        options.includeProjects = false
        let store = fixtureStore(directory.appending(path: "catalog"))
        _ = try await store.refresh()
        let stub = try script(#"""
        cd "$(dirname "$0")/../.." || exit 1
        tokens='"inputTokens":1,"outputTokens":0,"cacheCreationTokens":0,"cacheReadTokens":0'
        totals="$tokens,\"totalTokens\":1"
        case "$*" in
          *--config*)
            echo config >> calls
            if test -f pause; then exec sleep 20; fi
            if test -f reject; then exit 2; fi
            if test -f discover && ! grep -q '"gamma"' merged.json; then
                echo "{\"totals\":{$totals,\"unpricedModels\":[\"gamma\"]}}"
                exit 0
            fi
            echo "{\"totals\":{$totals,\"totalCost\":5}}";;
          *--offline*)
            echo plain >> calls
            echo "{\"totals\":{$totals,\"totalCost\":1,\"unpricedModels\":[\"alpha\",\"gpt-5\",\"beta\",\"priced\"]},
                   \"weekly\":[{$totals,\"period\":\"2026-W03\",\"agent\":\"all\",
                     \"modelsUsed\":[\"alpha\",\"anthropic/beta\"],
                     \"agents\":[{$totals,\"agent\":\"codex\",\"modelBreakdowns\":[
                       {$tokens,\"modelName\":\"OpenAI/GPT-5\",\"missingPricing\":false}]}]}],
                   \"session\":[{$totals,\"period\":\"today\",\"agent\":\"claude\",\"modelBreakdowns\":[
                     {$tokens,\"modelName\":\"PRICED\"}]}]}";;
          *)
            echo online >> calls
            echo "{\"totals\":{$totals,\"totalCost\":9}}";;
        esac
        """#, in: directory)
        executable = directory.appending(path: ".bun/bin/ccusage")
        try FileManager.default.createDirectory(at: executable.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: stub, to: executable)
        let resolver = CCUsageExecutableResolver(home: directory, currentDirectory: directory, isExecutable: { path in
            path.hasPrefix(directory.path + "/") && FileManager.default.isExecutableFile(atPath: path)
        }, shellProbe: { _ in nil }, bundledExecutableURL: nil, isAppBundle: false)
        provider = CCUsageCLIProvider(resolver: resolver, pricingStore: store,
                                      mergedConfigURL: config, userConfigURLs: [directory.appending(path: "user.json")])
    }

    func calls() throws -> [String] {
        try String(contentsOf: directory.appending(path: "calls"), encoding: .utf8)
            .split(separator: "\n").map(String.init)
    }

    func fetch() async throws -> RawUsagePayload {
        try await provider.fetchRawPayload(options: options)
    }
}

extension PricingCatalogTests {
    func testNoOverridesShadowExistingModelPrices() async throws {
        let dir = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let fixture = try await DeltaFixture(in: dir)
        _ = try await fixture.fetch()
        typealias Config = [String: [String: [String: ModelPricingEntry]]]
        let config = try JSONDecoder().decode(Config.self, from: Data(contentsOf: fixture.config))
        let overrides = try XCTUnwrap(config["defaults"]?["pricingOverrides"])
        // Agent breakdown protects openai/gpt-5, modelsUsed protects anthropic/beta,
        // and a session breakdown with no missingPricing flag protects PRICED.
        XCTAssertEqual(Set(overrides.keys), ["alpha"])
    }

    func testFailedColdRetryKeepsFirstReportAndLeavesCacheCold() async throws {
        let dir = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let fixture = try await DeltaFixture(in: dir)
        let reject = dir.appending(path: "reject")
        try Data().write(to: reject)
        let first = try await fixture.fetch()
        XCTAssertEqual(first.unified.totals.totalCost, 1)
        XCTAssertEqual(first.warnings.count, 1)
        XCTAssertTrue(try XCTUnwrap(first.warnings.first).hasPrefix("pricing-config:"))
        try FileManager.default.removeItem(at: reject)
        let second = try await fixture.fetch()
        XCTAssertEqual(second.unified.totals.totalCost, 5)
        XCTAssertEqual(try fixture.calls(), ["plain", "config", "plain", "config"])
    }

    func testWarmFailureFallsBackOnceAndClearsCache() async throws {
        let dir = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let fixture = try await DeltaFixture(in: dir)
        _ = try await fixture.fetch()
        let reject = dir.appending(path: "reject")
        try Data().write(to: reject)
        let fallback = try await fixture.fetch()
        XCTAssertEqual(fallback.unified.totals.totalCost, 1)
        XCTAssertTrue(try XCTUnwrap(fallback.warnings.last).hasPrefix("pricing-config:"))
        try FileManager.default.removeItem(at: reject)
        _ = try await fixture.fetch()
        XCTAssertEqual(try fixture.calls(), ["plain", "config", "config", "plain", "plain", "config"])
    }

    func testColdAndWarmConfigWriteFailuresKeepReports() async throws {
        let dir = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let fixture = try await DeltaFixture(in: dir)
        try FileManager.default.createDirectory(at: fixture.config, withIntermediateDirectories: false)
        let cold = try await fixture.fetch()
        XCTAssertEqual(cold.unified.totals.totalCost, 1)
        XCTAssertEqual(cold.warnings.count, 1)
        try FileManager.default.removeItem(at: fixture.config)
        _ = try await fixture.fetch()
        try FileManager.default.removeItem(at: fixture.config)
        try FileManager.default.createDirectory(at: fixture.config, withIntermediateDirectories: false)
        let warm = try await fixture.fetch()
        XCTAssertEqual(warm.unified.totals.totalCost, 1)
        XCTAssertEqual(warm.warnings.count, 1)
        XCTAssertEqual(try fixture.calls(), ["plain", "plain", "config", "plain"])
    }

    func testCancelledConfigPassDoesNotFallBackOrChangeCache() async throws {
        for warm in [false, true] {
            let dir = try temporaryDirectory()
            defer { try? FileManager.default.removeItem(at: dir) }
            let fixture = try await DeltaFixture(in: dir)
            if warm { _ = try await fixture.fetch() }
            let pause = dir.appending(path: "pause")
            try Data().write(to: pause)
            let task = Task { try await fixture.fetch() }
            let expected = warm ? ["plain", "config", "config"] : ["plain", "config"]
            let deadline = ContinuousClock.now + .seconds(5)
            while (try? fixture.calls()) != expected && ContinuousClock.now < deadline {
                try await Task.sleep(for: .milliseconds(10))
            }
            task.cancel()
            do { _ = try await task.value; XCTFail("Expected cancellation") }
            catch is CancellationError {}
            catch CCUsageError.cancelled {}
            XCTAssertEqual(try fixture.calls(), expected)
            try FileManager.default.removeItem(at: pause)
            _ = try await fixture.fetch()
            XCTAssertEqual(try fixture.calls(), expected + (warm ? ["config"] : ["plain", "config"]))
        }
    }

    func testOfflineToOnlineStartsWithoutOverrides() async throws {
        let dir = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        var fixture = try await DeltaFixture(in: dir)
        _ = try await fixture.fetch()
        fixture.options.offline = false
        let online = try await fixture.fetch()
        XCTAssertEqual(online.unified.totals.totalCost, 9)
        XCTAssertEqual(try fixture.calls(), ["plain", "config", "online"])
    }

    func testExecutableChangeInvalidatesWarmCache() async throws {
        let dir = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let fixture = try await DeltaFixture(in: dir)
        _ = try await fixture.fetch()
        let next = dir.appending(path: ".local/bin/ccusage")
        try FileManager.default.createDirectory(at: next.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: fixture.executable, to: next)
        _ = try await fixture.fetch()
        XCTAssertEqual(try fixture.calls(), ["plain", "config", "plain", "config"])
    }
}

extension PricingCatalogTests {
    func testMetadataMigrationAndLiveDiskLookup() async throws {
        let dir = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appending(path: "pricing_catalog_v1.json")
        let sidecar = dir.appending(path: "pricing_catalog_meta_v1.json")
        let store = fixtureStore(file)
        let initial = try await store.refreshDetailed()
        XCTAssertTrue(initial.meta.hasAllSources)
        XCTAssertEqual(try JSONDecoder().decode(PricingCatalogMeta.self, from: Data(contentsOf: sidecar)), initial.meta)
        try FileManager.default.removeItem(at: sidecar)
        let migrated = await store.loadMeta()
        XCTAssertEqual(migrated, initial.meta)
        XCTAssertTrue(FileManager.default.fileExists(atPath: sidecar.path))
        try Data("broken".utf8).write(to: sidecar)
        let repaired = await store.loadMeta()
        XCTAssertEqual(repaired, migrated)
        let names: Set<String> = ["openrouter/anthropic/Alpha", "only", "beta", "unknown"]
        let lookup = await store.lookupOverrides(for: names)
        let matches = try XCTUnwrap(lookup)
        XCTAssertEqual(Set(matches.keys), names.subtracting(["unknown"]))
        XCTAssertEqual(matches["openrouter/anthropic/Alpha"], initial.catalog.litellmEntries["alpha"])
        XCTAssertEqual(matches["only"], initial.catalog.litellmEntries["google/only"])
        XCTAssertEqual(matches["beta"], initial.catalog.modelsDevEntries["anthropic/beta"])
        let empty = await store.lookupOverrides(for: [])
        XCTAssertEqual(empty, [:])

        try Data("broken".utf8).write(to: file, options: .atomic)
        let fresh = PricingCatalogStore(storageURL: file)
        let metadataOnly = await fresh.loadMeta()
        XCTAssertEqual(metadataOnly, migrated)
        let invalid = await store.load()
        let missing = await store.lookupOverrides(for: names)
        XCTAssertNil(invalid)
        XCTAssertNil(missing)
        XCTAssertFalse(FileManager.default.fileExists(atPath: sidecar.path))
        try FileManager.default.removeItem(at: file)
        let removed = await store.loadMeta()
        XCTAssertNil(removed)
    }

    func testRetriedDigestMatchesWarmPassAndInvalidatesOnCatalogChange() async throws {
        let dir = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let fixture = try await DeltaFixture(in: dir)
        let provider = fixture.provider
        let first = try await provider.fetchRawPayloadIfChanged(options: fixture.options, previousDigest: nil)
        guard case .updated(let payload, let digest?) = first else { return XCTFail("Missing digest") }
        XCTAssertEqual(payload.unified.totals.totalCost, 5)
        let warm = try await provider.fetchRawPayloadIfChanged(options: fixture.options, previousDigest: digest)
        guard case .unchanged = warm else { return XCTFail("Expected configured digest") }
        let count = await provider.decodeCount
        XCTAssertEqual(count, 2)
        let catalog = dir.appending(path: "catalog")
        XCTAssertTrue(FileManager.default.fileExists(atPath: dir.appending(path: "catalog_meta.json").path))
        _ = try await fixtureStore(catalog).refresh()
        let changed = try await provider.fetchRawPayloadIfChanged(options: fixture.options, previousDigest: digest)
        guard case .updated(_, let next?) = changed else { return XCTFail("Expected updated catalog digest") }
        XCTAssertNotEqual(next, digest)
        XCTAssertEqual(try fixture.calls(), ["plain", "config", "config", "plain", "config"])
    }
}

extension PricingCatalogTests {
    func testDigestTracksEffectiveOverrideValuesAndIgnoresKeyOrder() async throws {
        let dir = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let fixture = try await DeltaFixture(in: dir)
        let user = dir.appending(path: "user.json")
        func save(_ fields: String) throws {
            try Data(#"{"defaults":{"pricingOverrides":{"alpha":{\#(fields)}}}}"#.utf8).write(to: user)
        }
        try save(#""inputCostPerToken":1,"outputCostPerToken":2"#)
        let provider = fixture.provider
        let first = try await provider.fetchRawPayloadIfChanged(options: fixture.options, previousDigest: nil)
        guard case .updated(_, let digest?) = first else { return XCTFail("Missing digest") }
        try save(#""outputCostPerToken":2,"inputCostPerToken":1"#)
        let reordered = try await provider.fetchRawPayloadIfChanged(options: fixture.options, previousDigest: digest)
        guard case .unchanged = reordered else { return XCTFail("Order should not affect prices") }
        try save(#""outputCostPerToken":3,"inputCostPerToken":1"#)
        let repriced = try await provider.fetchRawPayloadIfChanged(options: fixture.options, previousDigest: digest)
        guard case .updated(_, let next?) = repriced else { return XCTFail("Expected changed prices") }
        XCTAssertNotEqual(next, digest)
    }

    func testRepeatedPricingFailureAndRecovery() async throws {
        let dir = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let fixture = try await DeltaFixture(in: dir)
        let reject = dir.appending(path: "reject")
        try Data().write(to: reject)
        let provider = fixture.provider
        let first = try await provider.fetchRawPayloadIfChanged(options: fixture.options, previousDigest: nil)
        guard case .updated(let payload, let digest?) = first else { return XCTFail("Missing digest") }
        XCTAssertTrue(payload.warnings.last?.hasPrefix("pricing-config:") == true)
        let repeated = try await provider.fetchRawPayloadIfChanged(options: fixture.options, previousDigest: digest)
        guard case .unchanged = repeated else { return XCTFail("Expected identical fallback") }
        let count = await provider.decodeCount
        XCTAssertEqual(count, 1)
        try FileManager.default.removeItem(at: reject)
        let recovered = try await provider.fetchRawPayloadIfChanged(options: fixture.options, previousDigest: digest)
        guard case .updated(let retry, let next?) = recovered else { return XCTFail("Expected recovery") }
        XCTAssertTrue(retry.warnings.isEmpty)
        XCTAssertNotEqual(next, digest)
    }
}

extension PricingCatalogTests {
    func testUnreadableCatalogDoesNotCacheMissOrDigest() async throws {
        let dir = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let fixture = try await DeltaFixture(in: dir)
        let file = dir.appending(path: "catalog")
        let sidecar = dir.appending(path: "catalog_meta.json")
        let original = try Data(contentsOf: file)
        try Data("corrupt".utf8).write(to: file, options: .atomic)
        XCTAssertTrue(FileManager.default.fileExists(atPath: sidecar.path))

        let first = try await fixture.provider.fetchRawPayloadIfChanged(options: fixture.options, previousDigest: nil)
        guard case .updated(let plain, let digest) = first else { return XCTFail("Expected plain usage") }
        XCTAssertEqual(plain.unified.totals.totalCost, 1)
        XCTAssertNil(digest)
        XCTAssertFalse(FileManager.default.fileExists(atPath: sidecar.path))

        // Restore the same sync timestamp so a stale negative lookup would still suppress alpha.
        try original.write(to: file, options: .atomic)
        let next = try await fixture.provider.fetchRawPayloadIfChanged(options: fixture.options, previousDigest: digest)
        guard case .updated(let priced, _?) = next else { return XCTFail("Expected reusable priced report") }
        XCTAssertEqual(priced.unified.totals.totalCost, 5)
        XCTAssertTrue(FileManager.default.fileExists(atPath: sidecar.path))
        XCTAssertEqual(try fixture.calls(), ["plain", "plain", "config"])
    }

    func testConfiguredRetryDiscoversNewMissingModel() async throws {
        let dir = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let fixture = try await DeltaFixture(in: dir)
        try Data().write(to: dir.appending(path: "discover"))
        let provider = fixture.provider
        let first = try await provider.fetchRawPayloadIfChanged(options: fixture.options, previousDigest: nil)
        guard case .updated(let report, let digest) = first else { return XCTFail("Expected first retry") }
        XCTAssertEqual(report.unified.pricingStatus.missing, ["gamma"])
        XCTAssertNil(digest)

        let second = try await provider.fetchRawPayloadIfChanged(options: fixture.options, previousDigest: digest)
        guard case .updated(let priced, let finalDigest?) = second else { return XCTFail("Expected priced retry") }
        XCTAssertEqual(priced.unified.totals.totalCost, 5)
        typealias Config = [String: [String: [String: ModelPricingEntry]]]
        let config = try JSONDecoder().decode(Config.self, from: Data(contentsOf: fixture.config))
        let overrides = try XCTUnwrap(config["defaults"]?["pricingOverrides"])
        XCTAssertEqual(Set(overrides.keys), ["alpha", "gamma"])
        let third = try await provider.fetchRawPayloadIfChanged(options: fixture.options, previousDigest: finalDigest)
        guard case .unchanged = third else { return XCTFail("Expected stable digest") }
        XCTAssertEqual(try fixture.calls(), ["plain", "config", "config", "config", "config"])
    }

    func testSidecarDirectoryDoesNotPreventCatalogCommitOrMetadataFallback() async throws {
        let dir = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appending(path: "catalog.json")
        let sidecar = dir.appending(path: "catalog_meta.json")
        try FileManager.default.createDirectory(at: sidecar, withIntermediateDirectories: false)
        let marker = sidecar.appending(path: "keep")
        try Data().write(to: marker)
        let result = try await fixtureStore(file).refreshDetailed()
        XCTAssertTrue(result.didUpdate)
        XCTAssertNil(result.warning)
        let reopened = PricingCatalogStore(storageURL: file)
        let catalog = await reopened.load()
        let metadata = await reopened.loadMeta()
        XCTAssertEqual(catalog, result.catalog)
        XCTAssertEqual(metadata, result.meta)
        XCTAssertTrue(FileManager.default.fileExists(atPath: marker.path))
    }
}
