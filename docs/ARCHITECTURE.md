# TokenStats Architecture

TokenStats (`cn.yooss.tokenstats`) is a native macOS 14+ (`arm64`) SwiftUI dashboard and menu bar monitor for local AI coding usage. It ships as a self-contained `.app` bundle with a pinned native `arm64` `ccusage` binary (`v20.1.3`) and zero third-party Swift package dependencies.

## 1. Module & Target Layout

Defined in [Package.swift](../Package.swift) using Swift 6 strict concurrency (`swiftLanguageModes: [.v6]`):

```text
Sources/
├── TokenStatsCore/                 # Platform-independent logic (Foundation + CryptoKit)
│   ├── CLI/
│   │   ├── CCUsageExecutableResolver.swift   # Bundled-first binary & version probe
│   │   ├── CCUsageProcessRunner.swift        # Bounded subprocess execution + timeout
│   │   ├── CCUsageJSONModels.swift           # Decodable ccusage JSON report models
│   │   ├── CCUsageCLIProvider.swift          # Report queries, SHA-256 skip, pricing retry
│   │   └── MockUsageProvider.swift           # Test/preview provider
│   ├── Cache/
│   │   ├── RefreshCoordinator.swift          # Coalesces concurrent refreshes
│   │   ├── SnapshotDiskCache.swift           # Atomic v1 snapshot persistence
│   │   └── LogDirectoryWatcher.swift         # DispatchSource watcher on local log dirs
│   ├── Contracts/
│   │   ├── UsageDataProvider.swift           # Provider protocol, options, fetch results
│   │   ├── CLIStatus.swift                   # ResolvedCommand, CCUsageCLIStatus, errors
│   │   ├── CostMode.swift                    # auto / calculate / display / hide
│   │   ├── TimeRange.swift                   # Presets + custom date range + granularity
│   │   └── Preferences.swift                 # Persisted app preferences
│   ├── Pricing/
│   │   ├── ModelPricingEntry.swift           # Normalized per-token pricing entry
│   │   ├── PricingCatalog.swift              # Dual-source catalog + PricingCatalogMeta
│   │   ├── PricingParser.swift               # LiteLLM & models.dev parsers
│   │   ├── PricingCatalogStore.swift         # Conditional ETag fetch + metadata sidecar
│   │   └── CCUsageConfigMerger.swift         # Merges missing model prices w/ user config
│   ├── Projection/
│   │   ├── DashboardSnapshot.swift           # Immutable UI-ready snapshot structs
│   │   ├── DashboardProjector.swift          # Pure RawUsagePayload -> DashboardSnapshot
│   │   ├── ProjectionRows.swift              # Bucket, model, session & project rows
│   │   ├── ProjectionDetails.swift           # Unpriced status, cost provenance helpers
│   │   ├── UsageChartSeries.swift            # Gap-aware chart bucket & cost segments
│   │   ├── UsageChartScale.swift             # Dual-axis token & cost scale math
│   │   ├── CalendarHeatmapBuilder.swift      # Date bucketing helpers
│   │   ├── MenuBarLabelFormatter.swift       # 7 menu bar label styles + Hide Cost rules
│   │   └── TDFormat.swift                    # Compact token, currency, date, age formatters
│   ├── Localization/
│   │   ├── AppLanguage.swift                 # system / en / zh-Hans
│   │   └── L10n.swift                        # Bundle-safe string & model name lookup
│   └── Resources/
│       ├── en.lproj/Localizable.strings
│       └── zh-Hans.lproj/Localizable.strings
│
└── TokenStats/                     # macOS UI layer (SwiftUI + AppKit + Charts + ServiceManagement)
    ├── TokenStatsApp.swift         # Window, MenuBarExtra, Settings scenes & shortcuts
    ├── AppDelegate.swift           # Activation policy, sleep/wake hooks, window focus
    ├── State/
    │   ├── AppStore.swift          # @Observable @MainActor state & refresh lifecycle
    │   └── RecordRow.swift         # Sortable session/project row wrapper
    ├── Theme/
    │   ├── DesignTokens.swift      # TDColor light/dark tokens + TokenStatsMark shape
    │   ├── TDGlass.swift           # macOS 26 Liquid Glass wrappers w/ macOS 14-15 fallback
    │   ├── LocalizedText.swift     # Locale formatting extensions
    │   ├── NavigationIcon.swift    # Custom sidebar icons
    │   └── ToolIcon.swift          # Toolbar & utility icons
    ├── Views/
    │   ├── MainWindowView.swift    # Sidebar, seamless header, page switch, inspector host
    │   ├── OverviewView.swift      # 4-column KPI strip, dual-axis chart, Top-5 models
    │   ├── TrendsView.swift        # Day/Week/Month chart, agent stacking, usage ledger
    │   ├── ModelsView.swift        # Token-first distribution bars + sortable model ledger
    │   ├── SessionsView.swift      # By Session / By Project toggle + search + ledger
    │   ├── InspectorView.swift     # Trailing details inspector for models/sessions/projects
    │   ├── SettingsView.swift      # Cost/budget, appearance/language, system settings
    │   ├── MenuBarLabelSetting.swift # Live-preview 7-style menu bar picker
    │   ├── MenuBarPopoverView.swift  # Independent Today/7D/30D popover + 7-day chart
    │   └── CLIOnboardingView.swift # Engine error recovery surface
    └── Components/
        ├── UsageChart.swift        # Swift Charts dual-axis bar + cost curve + HoverPill
        ├── PeriodAxis.swift        # Adaptive date domain, ticks & bar widths
        ├── ModelRanking.swift      # Shared Top-N model bar list
        ├── ModelMetrics.swift      # Compact/full model metric readouts
        ├── RankingHeader.swift     # Token/Cost sort toggle + unpriced refresh cue
        ├── Ledger.swift            # Sortable tabular ledger component
        ├── TokenMix.swift          # Input/output/cache composition bar
        ├── Filters.swift           # Time range, custom date, agent filter pills
        └── Controls.swift          # Panels, segments, headings, gauges, hairlines
```

## 2. End-to-End Data Flow

```text
Local agent JSONL logs
        │
        ▼ (subprocesses: unified + claude instances)
Built-in arm64 ccusage (Contents/MacOS/ccusage)
        │
        ▼ (raw stdout bytes + SHA-256 DigestContext)
CCUsageCLIProvider ── unchanged digest? ──▶ UsageFetchResult.unchanged (skip decode/write)
        │
        ▼ changed
RefreshCoordinator (coalesces overlapping refreshes)
        │
        ├──▶ SnapshotDiskCache (~/Library/Caches/TokenStats/snapshot_cache_v1.json)
        ▼
AppStore (@Observable @MainActor)
        │
        ▼ (Task.detached background projection)
DashboardProjector ──▶ DashboardSnapshot (main window + independent popover snapshot)
        │
        ▼
SwiftUI Views + Swift Charts + MenuBarExtra
```

### Engine Resolution (`CCUsageExecutableResolver`)
- **Packaged `TokenStats.app`**: Resolves strictly `Bundle.main.url(forAuxiliaryExecutable: "ccusage")` (`Contents/MacOS/ccusage`). It never shells out to external PATH binaries in release bundles.
- **Unbundled development (`swift run TokenStats`)**: Checks `build/vendor/ccusage-*/ccusage` first, then standard local installation paths (`/opt/homebrew/bin`, `/usr/local/bin`, `~/.bun/bin`, etc.), and finally a bounded login-shell `command -v` probe.

### Queries & SHA-256 Skip-on-Unchanged (`CCUsageCLIProvider`)
Each refresh runs two concurrent `ccusage` commands:
1. **Unified report**: `daily --sections daily,weekly,monthly,session --by-agent --breakdown --json` (plus `--offline`, `--mode <mode>` or `--no-cost`, `--timezone <id>`, and optional `--config <merged_path>`).
2. **Project instances report**: `claude daily --instances --json` (optional; failures become non-fatal warnings while preserving the unified report).

Before JSON decoding, `CCUsageCLIProvider` hashes a length-prefixed SHA-256 stream over:
- `DigestContext` (query options, CLI version, pricing metadata, instance warning state)
- Merged pricing override JSON bytes (when active)
- Raw `unified` and `instances` stdout buffers

If the digest matches `previousDigest`, `CCUsageCLIProvider` returns `.unchanged(fetchedAt:)` immediately—skipping JSON decoding, re-projection, and disk cache writes. When a day rolls over across midnight, `AppStore.reprojectIfDayChanged()` forces a lightweight re-projection.

### Caching, Watching & Power Efficiency
- **`SnapshotDiskCache`**: Reads/writes `~/Library/Caches/TokenStats/snapshot_cache_v1.json` atomically inside `autoreleasepool` blocks. A monotonic `generation` counter prevents stale out-of-order writes. At launch, the last cached snapshot renders immediately before the first live CLI refresh finishes.
- **`LogDirectoryWatcher` & Polling**: Watches local agent directories with `DispatchSourceFileSystemObject` alongside a configurable polling interval (`30s`, `1m`, `5m`, or `Manual`). `AppDelegate` notifies `AppStore.sleep(true/false)` on system sleep/wake to cancel in-flight work and suspend timers while asleep.
- **Background Projection**: `AppStore.project()` cancels superseded projections via `projectionGeneration` and executes `DashboardProjector.project(...)` off the main actor. Filter changes (range, agent, search, granularity, sort order) re-project the in-memory `RawUsagePayload` without re-invoking `ccusage`.

## 3. Supplemental Pricing & Models Sync

`ccusage` ships with an offline pricing snapshot and runs with `--offline` by default. To price newly released models without shipping stale hardcoded tables:

1. **`PricingCatalogStore`** downloads public model catalogs in parallel from:
   - LiteLLM (`model_prices_and_context_window.json`)
   - `models.dev` (`api.json`)
2. Requests send `If-None-Match` with stored ETags (`304 Not Modified` reuses cached entries). If one source fails while the other succeeds, the failing source's cached entries are retained and a non-blocking warning is surfaced.
3. Full entries are written atomically to `~/Library/Application Support/TokenStats/pricing_catalog_v1.json`, accompanied by a tiny metadata-only sidecar (`pricing_catalog_meta_v1.json`, storing `schemaVersion`, `syncedAt`, `modelCount`, and `hasAllSources`). At launch and during routine refreshes, `AppStore` and `CCUsageCLIProvider` read only the sidecar—keeping idle memory low (~69 MB RSS).
4. **Delta Override Injection**: When `ccusage` reports unpriced models (`pricingStatus.missing`), `CCUsageCLIProvider` calls `pricingStore.lookupOverrides(for: candidates)` inside an `autoreleasepool`, then uses `CCUsageConfigMerger` to write `~/Library/Caches/TokenStats/merged_ccusage_config.json`. User overrides from existing `ccusage.json` files always take priority over synced entries.
5. **Auto-Sync Guard**: If cost display is enabled, unpriced models appear in the report, and either pricing source has not yet been synced locally, `AppStore` performs at most one silent sync attempt per app launch.

## 4. Localization Architecture

`L10n.swift` locates `TokenStats_TokenStatsCore.bundle` inside `Bundle.main.resourceURL` (packaged app) or `Bundle.module` (SwiftPM tests/dev), selecting `en.lproj` or `zh-Hans.lproj` based on `Preferences.language` (`System`, `English`, or `简体中文`). All UI surfaces inject `.environment(\.locale, store.effectiveLocale)` so language changes apply immediately without relaunching.

## 5. Build, Packaging & Release Pipeline

- **`scripts/fetch_ccusage.sh`**: Downloads `@ccusage/ccusage-darwin-arm64@20.1.3` from npm into `build/vendor/`, verifies pinned SHA-256 hashes for both the `.tgz` archive and extracted `ccusage` Mach-O binary, and reuses the verified cache offline.
- **`scripts/bundle_app.sh`**:
  1. Compiles `Resources/AppIcon.icon` via `xcrun actool` into `Assets.car` + `AppIcon.icns` (falls back to checked-in `Resources/AppIcon.icns` when only Command Line Tools are installed).
  2. Builds `TokenStats` in release mode targeting `arm64` (`-platform_version macos 14.0`).
  3. Assembles `build/TokenStats.app` (`TokenStats`, `ccusage`, `Info.plist`, icon assets, `LICENSE`, `THIRD_PARTY_LICENSES/ccusage-LICENSE`, `.lproj` strings, and `TokenStats_TokenStatsCore.bundle`).
  4. Strips non-system local host `LC_RPATH` entries (such as Xcode toolchain and cryptex paths) from `Contents/MacOS/TokenStats` via `install_name_tool -delete_rpath` and verifies cleanliness with `otool -l`.
  5. Signs bottom-up (`Contents/MacOS/ccusage` then `TokenStats.app`), enabling `--options runtime --timestamp` when `CODESIGN_IDENTITY != "-"`, and runs `codesign --verify --deep --strict`.
- **`scripts/release_dmg.sh`**:
  1. Invokes `scripts/bundle_app.sh` with the requested `CODESIGN_IDENTITY`.
  2. Stages `TokenStats.app` + `/Applications` symlink in a clean temporary directory and creates a compressed UDZO image (`dist/TokenStats-<version>-arm64.dmg`) via native `hdiutil create`.
  3. For Developer ID builds, signs the `.dmg`, optionally submits to `xcrun notarytool submit --wait`, staples & validates with `xcrun stapler`, and runs Gatekeeper `spctl` checks on both `.app` and `.dmg`.
  4. Writes `dist/TokenStats-<version>-arm64.dmg.sha256`.

## 6. Testing Strategy

`Tests/TokenStatsTests/` runs completely offline with fixture JSON payloads and injected subprocess stubs:
- **Core decoding & projection**: `CCUsageJSONDecodingTests`, `DashboardProjectorTests`, `MenuBarLabelTests`, `LocalizationAndFormattingTests`
- **CLI, caching & concurrency**: `CLIProviderTests`, `ProcessRunnerTests`, `ExecutableResolverTests`, `CacheAndCoalescingTests`, `PricingCatalogTests`
- **State & preferences**: `AppStoreTests`
- **Opt-in live smoke test**: `RealCCUsageSmokeTests` (gated behind `TOKENSTATS_REAL_SMOKE=1`)
