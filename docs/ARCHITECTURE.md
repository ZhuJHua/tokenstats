# TokenDeck — Technical Architecture (v1.0)

> Open-source native macOS SwiftUI (macOS 14.0+ Sonoma, Swift 6) usage dashboard & `MenuBarExtra` utility powered by [`ccusage`](https://github.com/ccusage/ccusage) v20.x.

---

## 1. Scope & Architectural Principles

### v1.0 Scope (`ccusage` CLI-Backed Engine)
- **Single-source accuracy via `ccusage` CLI**: v1.0 delegates all log discovery, deduplication, multi-agent parsing (all 20 supported agents including Claude Code, Codex, Antigravity, Gemini CLI, OpenCode, Copilot CLI, etc.), pricing calculation, and 5-hour billing block math directly to the `ccusage` Rust CLI via `--json`.
- **Clean protocol abstraction for v2.0**: All UI state and view projections depend on `UsageDataProvider` (`Sendable` protocol). v1.0 ships `CCUsageCLIProvider`; a native Swift JSONL engine + bundled pricing catalog can plug into the same protocol in v2.0 with zero UI refactor.
- **Instant UI responsiveness**:
  - Disk-backed snapshot cache renders the last known dashboard in `<50 ms` on launch while refreshing asynchronously in the background.
  - Because `ccusage daily --sections daily,weekly,monthly,session --by-agent --breakdown --json` returns per-day, per-agent, and per-model breakdowns in a single call, switching time ranges (`Today`, `7D`, `30D`, `This Month`, `All Time`) and agent filters happens **in-memory in `<5 ms`** without re-spawning the CLI.
- **100% real data — zero synthetic metrics**: Every KPI, chart, table, and heatmap maps directly to verified `ccusage --json` fields (e.g., Calendar Contribution Heatmap from `daily[]` + 5h Block Activity Strip from `blocks[]`, rather than fabricated hourly bins).
- **Native macOS 14+ craftsmanship**: `NavigationSplitView` main dashboard + `MenuBarExtra(.window)` popover + Apple `Swift Charts` + `SMAppService` Launch at Login + strict Swift 6 concurrency (`Sendable`, actor-isolated I/O, `@MainActor` UI state).

---

## 2. Repository & SwiftPM Package Structure

```text
token_dashboard/
├── Package.swift                           # swift-tools-version: 6.0, platforms: [.macOS(.v14)]
├── docs/
│   ├── ARCHITECTURE.md                     # This document
│   └── DESIGN_SPEC.md                      # Visual tokens, typography, layout & chart specs
├── scripts/
│   └── bundle_app.sh                       # Builds release binary & assembles build/TokenDeck.app
├── Resources/
│   ├── Info.plist                          # Bundle metadata, LSMinimumSystemVersion 14.0
│   └── AppIcon.icns                        # macOS app icon
├── Sources/
│   ├── TokenDeckCore/                      # Pure Foundation library (headless, unit-testable)
│   │   ├── Contracts/
│   │   │   ├── UsageDataProvider.swift     # Protocol for v1.0 CLI & future v2.0 native engine
│   │   │   ├── CLIStatus.swift             # Executable mode, detected version, error diagnostics
│   │   │   ├── CostMode.swift              # auto, calculate, display, hide (--no-cost)
│   │   │   └── TimeRange.swift             # today, last7d, last30d, thisMonth, allTime, custom
│   │   ├── CLI/
│   │   │   ├── CCUsageExecutableResolver.swift # Auto-detect binary + login-shell PATH + bunx/npx fallback
│   │   │   ├── CCUsageProcessRunner.swift  # Async Process runner (concurrent pipe drain, cancel, timeout)
│   │   │   ├── CCUsageJSONModels.swift     # Verified v20.x Codable DTOs (unified, blocks, instances)
│   │   │   └── CCUsageCLIProvider.swift    # UsageDataProvider impl orchestrating parallel CLI queries
│   │   ├── Projection/
│   │   │   ├── DashboardSnapshot.swift     # Immutable Sendable UI-ready model
│   │   │   ├── DashboardProjector.swift    # Fast in-memory range/agent filtering, KPIs, deltas, models
│   │   │   └── CalendarHeatmapBuilder.swift # Weeks × 7 days heatmap from daily[] + 5h blocks strip
│   │   └── Cache/
│   │       ├── SnapshotDiskCache.swift     # Actor-isolated JSON cache in ~/Library/Caches/TokenDeck/
│   │       └── RefreshCoordinator.swift    # Single-flight coalescing, polling timer, optional mtime watcher
│   └── TokenDeck/                          # Executable SwiftUI macOS App target
│       ├── TokenDeckApp.swift              # @main: Window("TokenDeck") + MenuBarExtra(.window) + Settings
│       ├── AppDelegate.swift               # ActivationPolicy (.regular / .accessory) & Dock toggle
│       ├── State/
│       │   ├── DashboardStore.swift        # @MainActor @Observable view model
│       │   └── SettingsStore.swift         # AppStorage / UserDefaults configuration
│       ├── Theme/
│       │   └── DesignTokens.swift          # Exact Light/Dark TDColor, typography, spacing (DESIGN_SPEC.md)
│       ├── Views/
│       │   ├── MainWindowView.swift        # NavigationSplitView + unified Toolbar + CLI-missing state
│       │   ├── OverviewView.swift          # 4 KPI cards, stacked tokens, cost trend, donut, calendar heatmap
│       │   ├── TrendsView.swift            # Daily/Weekly/Monthly + stacked bar + sortable table
│       │   ├── ModelsView.swift            # Per-model bars, cache hit %, pricing provenance pills
│       │   ├── SessionsView.swift          # Sessions & Projects (--instances) + slide-over Inspector
│       │   ├── BillingBlocksView.swift     # Active 5h block hero + historical blocks/gaps timeline
│       │   ├── SettingsView.swift          # CLI path/runner/test, refresh interval, CLI flags, Login Item
│       │   ├── CLIOnboardingView.swift     # Friendly "ccusage not found" install guide + Retry/Fallback
│       │   └── MenuBarPopoverView.swift    # Compact 364pt MenuBarExtra popover
│       └── Components/
│           ├── KPICardView.swift
│           ├── TokenStackedChart.swift
│           ├── CostTrendChart.swift
│           ├── ModelDonutChart.swift
│           ├── CalendarHeatmapView.swift
│           └── BlockProgressCard.swift
└── Tests/
    └── TokenDeckTests/
        ├── Fixtures/                       # Captured anonymized ccusage v20.x --json outputs
        ├── CCUsageJSONDecodingTests.swift  # Unified, blocks, instances, --no-cost, unpriced/estimated
        ├── ExecutableResolverTests.swift   # Path discovery, custom path, bunx/npx fallback, missing CLI
        ├── ProcessRunnerTests.swift        # Large stdout (>64KB pipe), stderr, timeout, cancellation
        ├── DashboardProjectorTests.swift   # Range/agent filtering, KPIs, deltas, cache hit %, heatmap
        └── CacheAndCoalescingTests.swift   # Disk cache roundtrip & single-flight refresh coalescing
```

### `Package.swift` & `.app` Bundle Packaging
- **Targets**:
  - `TokenDeckCore` (`.target`): pure `Foundation` (no SwiftUI/AppKit), ensuring headless `swift test` runs cleanly in CI.
  - `TokenDeck` (`.executableTarget`, dependencies: `["TokenDeckCore"]`): SwiftUI + Charts + ServiceManagement + AppKit.
  - `TokenDeckTests` (`.testTarget`, dependencies: `["TokenDeckCore"]`, resources: `[.copy("Fixtures")]`).
- **macOS `.app` Assembly (`scripts/bundle_app.sh`)**:
  - Raw SwiftPM binaries lack an `.app` bundle identity, which breaks `SMAppService.mainApp`, `UserDefaults` domain stability, app icon display, and `MenuBarExtra` polish.
  - `scripts/bundle_app.sh` builds `swift build -c release`, assembles `build/TokenDeck.app/Contents/{MacOS,Resources}`, places the executable strictly at `Contents/MacOS/TokenDeck` (with `CFBundleExecutable = TokenDeck` in `Info.plist`), writes `Info.plist` (`CFBundleIdentifier = com.tokendeck.app`, `CFBundlePackageType = APPL`, `LSMinimumSystemVersion = 14.0`, `NSHighResolutionCapable = true`), copies `AppIcon.icns` into `Contents/Resources/`, and ad-hoc codesigns (`codesign --force --deep --sign - build/TokenDeck.app`).
  - **Resource safety (`Bundle.module` quirk)**: SwiftPM 6.0's generated `Bundle.module` accessor searches `Bundle.main.bundleURL/<bundle>` (app root, not `Contents/Resources`) and falls back to an absolute build path. In v1.0, `TokenDeckCore` ships **zero runtime resources** (test fixtures live solely in `TokenDeckTests`), completely avoiding `Bundle.module` relocation failures. Packaging verification must launch a relocated copy of `build/TokenDeck.app` outside the build tree.
  - **Dock vs Menu-Bar-Only Mode & Reachability Guard**: `Info.plist` sets `LSUIElement = false` so launching the `.app` opens the main Dashboard window cleanly. A Settings toggle ("Menu Bar Only / Hide Dock Icon") switches `NSApp.setActivationPolicy(.accessory)` vs `.regular` at runtime. **Reachability invariant**: the app never permits both Dock icon and `MenuBarExtra` to be hidden simultaneously (disabling `showMenuBarExtra` forces `.regular` policy; closing the last window keeps the app alive in the menu bar when `MenuBarExtra` is active). Clicking "Open Dashboard" from the popover calls `NSApp.activate(ignoringOtherApps: true)` and `openWindow(id: "dashboard")`.

---

## 3. Data Layer (`TokenDeckCore`)

### 3.1 Provider Protocol (`UsageDataProvider`)
```swift
public struct UsageQueryOptions: Sendable, Hashable, Codable {
    public var costMode: CostMode             // .auto, .calculate, .display, .hide
    public var offline: Bool                  // passes --offline (default: true for speed)
    public var tokenLimit: BlockTokenLimit    // .max or .fixed(Int)
    public var timezoneIdentifier: String?    // optional --timezone override
    public var sinceYYYYMMDD: String?         // optional custom lower bound
    public var untilYYYYMMDD: String?         // optional custom upper bound
    public var includeProjects: Bool          // whether to also query `claude daily --instances`
}

public protocol UsageDataProvider: Sendable {
    func checkStatus() async -> CCUsageCLIStatus
    func fetchRawPayload(options: UsageQueryOptions) async throws -> RawUsagePayload
}
```
This keeps v1.0 focused cleanly on `CCUsageCLIProvider` while allowing v2.0 to drop in `NativeJSONLProvider` cleanly.

### 3.2 `ccusage` Executable Resolution (`CCUsageExecutableResolver`)
GUI `.app` bundles launched from Finder/Spotlight receive a minimal `PATH` (`/usr/bin:/bin:/usr/sbin:/sbin`) and **do not** see Homebrew, Bun, npm, nvm, or Volta binaries. `CCUsageExecutableResolver` solves this deterministically:

1. **Executable Modes (user-configurable in Settings)**:
   - `.autoDetect` *(default)*: resolves a direct `ccusage` binary first, then optionally falls back to `bunx` / `npx` if enabled.
   - `.customPath(String)`: uses the user-specified binary path verbatim (validated for executable permission).
   - `.bunx`: invokes `<resolved-bunx> ccusage ...`.
   - `.npx`: invokes `<resolved-npx> -y ccusage ...`.
2. **Search Strategy for `.autoDetect`**:
   - Check known absolute paths first (zero subprocess cost):
     - `/opt/homebrew/bin/ccusage` (Apple Silicon Homebrew)
     - `/usr/local/bin/ccusage` (Intel Homebrew / global npm)
     - `~/.bun/bin/ccusage`
     - `~/.npm-global/bin/ccusage`
     - `~/.volta/bin/ccusage`
     - `~/.local/bin/ccusage`
     - `~/.nix-profile/bin/ccusage`
   - If not found, run a one-time cached login-shell probe (`/bin/zsh -lc "command -v ccusage"`, `2s` timeout) to pick up nvm/asdf/mise/custom shell installations.
   - Same path resolution applies to locating `bunx` / `npx` when fallback or explicit runner mode is active.
3. **Version & Diagnostics**:
   - Runs `<resolved> --version` (`5s` timeout) and parses `ccusage 20.1.3`.
   - If no executable is found, emits `.missing` so the UI renders `CLIOnboardingView` with one-click copyable install commands (`npm i -g ccusage` / `bun i -g ccusage`), `Use bunx / npx Fallback`, `Configure Path`, and `Retry Detection`.

### 3.3 Safe Async Subprocess Execution (`CCUsageProcessRunner`)
- **Direct URL execution**: Launches via `Process.executableURL` + explicit `arguments: [String]` (never shell string interpolation).
- **Pipe deadlock & memory-cap protection**: On macOS, stdout/stderr pipes have a ~64 KB kernel buffer. Because `ccusage --sections daily,weekly,monthly,session --by-agent --json` can exceed several megabytes (e.g., 3,800+ sessions), `CCUsageProcessRunner` drains **both** `stdout` and `stderr` asynchronously on concurrent tasks from launch through EOF *before* awaiting process exit, enforcing bounded caps (e.g., `64 MB` stdout cap, `256 KB` stderr cap) so runaway output cannot exhaust memory.
- **Clean GUI environment & consistent flags**: Injects `LOG_LEVEL=0`, `NO_COLOR=1`, and a GUI-appropriate `PATH` (`/opt/homebrew/bin:/usr/local/bin:~/.bun/bin:~/.volta/bin:~/.npm-global/bin:/usr/bin:/bin`) so `bunx`/`npx`/Node wrappers find their interpreter. Passes `--timezone`, `--start-of-week`, `--offline`, and `--mode` / `--no-cost` consistently across `daily` and `blocks` queries.
- **Cancellation, Timeout & Reaping**: Wraps execution in `withTaskCancellationHandler` so cancelling a Swift `Task` sends `SIGTERM` (escalating to `SIGKILL` after 1s), reaps the child, and bounds the post-exit pipe drain wait (e.g., `1s`) so an orphaned descendant holding stdout open cannot hang cancellation. Default timeouts: `30s` for direct binary, `60s` for first-run `bunx`/`npx`.
- **Exit handling**: Non-zero exit codes surface sanitized `stderr` excerpts in a typed `CCUsageError` (`.notInstalled`, `.timeout`, `.nonZeroExit(code, stderr)`, `.outputLimitExceeded`, `.invalidJSON(context)`).

### 3.4 Verified Live `ccusage` v20.1.3 `--json` Contracts
Verified directly against `ccusage 20.1.3` on this machine (4 detected local agents: `antigravity`, `claude`, `codex`, `zcode`; 207 daily rows, 3,803 sessions, 151 blocks):

#### Query A — Unified Multi-Section Report (Primary)
```bash
ccusage daily --sections daily,weekly,monthly,session --by-agent --breakdown --json [--offline] [--mode auto|calculate|display | --no-cost]
```
- **Observed latency**: ~1.0s warm direct binary across 207 days / 3,803 sessions.
- **Exact verified JSON shape**:
  - Top-level: `daily: [CCUsagePeriodRow]`, `weekly: [CCUsagePeriodRow]`, `monthly: [CCUsagePeriodRow]`, `session: [CCUsageSessionRow]`, `totals: CCUsageTotals`.
  - `CCUsagePeriodRow`:
    - `period: String` (`"YYYY-MM-DD"` for daily/weekly, `"YYYY-MM"` for monthly)
    - `agent: String` (`"all"` in unified rows)
    - `agents: [CCUsageAgentSlice]?` (populated by `--by-agent`; each slice has `agent`, token counts, `totalCost?`, `modelsUsed`, `modelBreakdowns`)
    - `inputTokens: Int`, `outputTokens: Int`, `cacheCreationTokens: Int`, `cacheReadTokens: Int`, `totalTokens: Int`
    - `totalCost: Double?` (**Optional** — omitted under `--no-cost`!)
    - `modelsUsed: [String]`
    - `modelBreakdowns: [CCUsageModelBreakdown]`
    - `metadata: CCUsagePeriodMetadata?` (`agents: [String]?`)
  - `CCUsageSessionRow`:
    - `period: String` (session ID / identifier), `agent: String`, token counts, `totalCost: Double?`, `modelsUsed: [String]`, `modelBreakdowns: [CCUsageModelBreakdown]`, `metadata: CCUsageSessionMetadata?` (`lastActivity: String?`, `reasoningOutputTokens: Int?`).
  - `CCUsageModelBreakdown`:
    - `modelName: String`, `inputTokens: Int`, `outputTokens: Int`, `cacheCreationTokens: Int`, `cacheReadTokens: Int`
    - `cacheCreation1hTokens: Int?` (Claude 1h TTL cache write subset)
    - `cost: Double?` (omitted under `--no-cost`)
    - `storedCost: Double?` (present in `auto` mode when log recorded costUSD)
    - `missingPricing: Bool?`, `estimatedPricing: Bool?`
    - `tierBreakdowns: [CCUsageTierBreakdown]?` (`tier`, `inputTokens`, `outputTokens`, `cacheCreationTokens`, `cacheReadTokens` — emitted for Codex service tiers)
  - `CCUsageTotals`:
    - `inputTokens`, `outputTokens`, `cacheCreationTokens`, `cacheReadTokens`, `totalTokens`, `totalCost: Double?`, `unpricedModels: [String]?`, `estimatedModels: [String]?`.

#### Query B — Claude 5-Hour Billing Blocks (Parallel with Query A)
```bash
ccusage claude blocks --json [--offline] [--no-cost] [--token-limit max|<N>]
```
- **Observed latency**: ~136 ms across 151 blocks.
- **Exact verified JSON shape**:
  - Top-level: `blocks: [CCUsageBlock]` (no `totals` object).
  - `CCUsageBlock`:
    - `id: String`, `startTime: String` (ISO-8601 UTC), `endTime: String`, `actualEndTime: String?`
    - `isActive: Bool`, `isGap: Bool`, `entries: Int`, `models: [String]`
    - `tokenCounts: CCUsageBlockTokenCounts` (`inputTokens`, `outputTokens`, `cacheCreationInputTokens`, `cacheReadInputTokens`)
    - `totalTokens: Int`, `costUSD: Double?` (omitted under `--no-cost`)
    - `burnRate: CCUsageBurnRate?` (`tokensPerMinute: Double`, `tokensPerMinuteForIndicator: Double?`, `costPerHour: Double?`)
    - `projection: CCUsageProjection?` (`totalTokens: Int`, `totalCost: Double?`, `remainingMinutes: Double`)
    - `tokenLimitStatus: CCUsageTokenLimitStatus?` (`limit: Int`, `projectedUsage: Int`, `percentUsed: Double`, `status: String` — e.g. `"ok"`, `"warning"`, `"exceeds"` / case-insensitive enum)
    - `usageLimitResetTime: String?`

#### Query C — Claude Project Instances (Optional / Parallel for Sessions & Projects Tab)
```bash
ccusage claude daily --instances --json [--offline] [--mode ... | --no-cost]
```
- **Observed latency**: ~122 ms.
- **Exact verified JSON shape**:
  - Top-level: `projects: [String: [CCUsageProjectDailyRow]]` (dictionary keyed by project folder ID) + `totals: CCUsageTotals`.
  - `CCUsageProjectDailyRow`: uses `date: String` (NOT `period`), `project: String`, token counts, `totalCost: Double?`, `modelsUsed`, `modelBreakdowns`.
- **Important defensive decoding rule**: All decoders ignore unknown future keys (`JSONDecoder` default behavior) and treat optional cost/metadata/provenance fields as optionals so future `ccusage` minor releases never break parsing.

### 3.5 In-Memory Projection & Real-Data View Mapping (`DashboardProjector`)
`DashboardProjector` is a pure, deterministic `Sendable` transformation `(RawUsagePayload, FilterState, now: Date, calendar: Calendar) -> DashboardSnapshot`. Each projection captures a single `now`, explicit Gregorian `Calendar`, user `TimeZone`, and `firstWeekday` (default Monday = 2), defining all local report windows as half-open intervals `[start, end)` so 23h/25h DST days and fractional-offset timezones (e.g., `Asia/Kathmandu`) bucket cleanly while billing blocks retain their UTC timestamps:

| UI Surface / View | Exact `ccusage --json` Source | Notes |
| --- | --- | --- |
| **Overview — 4 KPI Cards** | Filtered `daily[]` + active `blocks[]` | Previous-period % delta computed cleanly from earlier dates in `daily[]`; Cache Hit % = `cacheRead / max(1, input + cacheRead + cacheCreation)`. |
| **Overview — Stacked Token Chart** | Filtered `daily[]` (or `weekly[]` / `monthly[]` for >90d) | Stacked `BarMark` for `Input`, `Output`, `Cache Read`, `Cache Write`. |
| **Overview — Cost Trend Chart** | Filtered `daily[]` | `AreaMark` + `LineMark` + Average/Budget `RuleMark` (switches to Total Tokens trend in `Hide Cost` mode). |
| **Overview — Model Share Donut** | Aggregated `modelBreakdowns[]` from filtered `daily[]` | `SectorMark` top 6 models + "Other", with live hover center readout. |
| **Overview — Activity Heatmap** | `daily[]` (+ optional `blocks[]` strip) | **100% real data**: Calendar Contribution Heatmap (weeks × 7 days from `daily[]` dates) + optional 5h Blocks Activity Strip from `blocks[]`. No synthetic hourly data. |
| **Usage & Trends** | `daily[]`, `weekly[]`, `monthly[]` + `agents[]` | Instant granularity & agent switching; sortable table with provenance pills. |
| **Models** | Aggregated `modelBreakdowns[]` across selected range | Per-model bars, cache hit %, `Stored` / `Calculated` / `Estimated` / `Unpriced` badges (from `storedCost`, `estimatedPricing`, `missingPricing`). |
| **Sessions & Projects** | `session[]` + `projects` (`--instances`) | Toggle `Sessions` (all agents) vs `Projects` (Claude `--instances`), search/sort, slide-over Inspector showing `modelBreakdowns[]` & `tierBreakdowns[]`. |
| **Billing Blocks (5h Live)** | `blocks[]` from `claude blocks` | Active window hero (`burnRate`, `projection`, `tokenLimitStatus`), plus historical blocks & `isGap` inactive periods. |
| **Menu Bar Popover** | Same `DashboardSnapshot` sliced to `Today`/`7D`/`30D` | Zero extra CLI calls when switching popover range or opening main window. |

### 3.6 Caching, Single-Flight Coalescing & Refresh Scheduling
- **`SnapshotDiskCache` (Actor)**:
  - Stores the last valid `RawUsagePayload` + `fetchedAt` + `queryOptions` + schema version in `~/Library/Caches/TokenDeck/snapshot_cache_v1.json` using atomic writes (`.atomic`).
  - Guards cache writes and `DashboardStore` UI publication with a **monotonically increasing generation counter** (`refreshGeneration: UInt64`) so a cancelled or slower in-flight refresh can never overwrite a newer result.
  - On app launch, immediately hydrates `DashboardStore` from disk cache (`<50 ms` first paint) and marks status as `"Syncing…"` while running a background refresh.
- **`RefreshCoordinator` (Actor)**:
  - **Single-flight coalescing**: Deduplicates overlapping refresh triggers for identical `UsageQueryOptions`. If `UsageQueryOptions` change (e.g., user toggles `CostMode` or `Offline`), cancels the in-flight `Task` (terminating its child `Process`), increments `refreshGeneration`, and launches a fresh query.
  - **Polling & Live Triggers**:
    - Configurable timer: `30s`, `1m` *(default)*, `5m`, or `Manual`.
    - Manual refresh via `⌘R` or toolbar/popover button.
    - Optional lightweight log-change watcher: uses a non-capturing `@convention(c)` `FSEvents` callback owned by a serial actor/queue with idempotent stop/invalidate/release quiescence (covering initially absent roots, rescanning on `MustScanSubDirs`), coupled with **both** a trailing `2s` debounce **and** a `15s` maximum flush delay (so continuous agent writes cannot starve refreshes indefinitely), pausing automatically on `NSWorkspace.willSleepNotification`.

---

## 4. SwiftUI App Layer (`TokenDeck`)

- **State & Concurrency**:
  - `DashboardStore` (`@MainActor @Observable`): owns `rawPayload`, `snapshot`, `cliStatus`, `filterState` (`timeRange`, `selectedAgent`, `granularity`, `selectedSection`), `isRefreshing`, `lastUpdated`, `errorBanner`.
  - Filtering (`timeRange`, `selectedAgent`, search text, sort order) re-runs `DashboardProjector` synchronously/asynchronously in `<5 ms` without invoking `ccusage`.
  - `SettingsStore`: `@AppStorage` / `UserDefaults` wrapper for CLI executable mode, custom path, refresh interval, `offline`, `costMode`, `tokenLimit`, menu bar display style (`Icon Only` / `$ Today` / `5h Block %`), Dock visibility, and appearance.
- **Scenes (`TokenDeckApp`)**:
  - `Window("TokenDeck", id: "dashboard")`: single-instance main window (`defaultSize(width: 1220, height: 780)`, `minWidth: 960, minHeight: 620`, `.windowToolbarStyle(.unified)`).
  - `MenuBarExtra(isInserted: $settings.showMenuBarExtra)`: `.menuBarExtraStyle(.window)` presenting `MenuBarPopoverView` (`364pt` wide) with dynamic menu bar label.
  - `Settings`: native `⌘,` Preferences window sharing `SettingsView`.
- **Swift Charts**:
  - Native `import Charts` (macOS 14+): `BarMark`, `AreaMark`, `LineMark`, `RuleMark`, `SectorMark`, `RectangleMark`, `.chartXSelection`, `.chartAngleSelection`, `.monospacedDigit()` on all numeric labels.
- **Launch at Login**:
  - Uses `ServiceManagement.SMAppService.mainApp` directly (zero third-party dependency on macOS 14+), driving toggle state from `SMAppService.mainApp.status` (explicitly handling `.enabled`, `.notRegistered`, `.requiresApproval`, and `.notFound`) and surfacing registration errors clearly when running outside a signed `.app` bundle during local dev.

---

## 5. Acceptance Criteria & Unit Test Plan

### Acceptance Criteria (v1.0)
1. **Build & Test**: `swift build` and `swift test` pass cleanly under Swift 6 strict concurrency with zero warnings; `./scripts/bundle_app.sh` produces a clickable `build/TokenDeck.app`.
2. **Real-Data Fidelity**: Against live `ccusage v20.x` on local logs, all KPIs, charts, model breakdowns, sessions, projects, and 5h billing blocks render accurately with zero decoding errors across `auto`, `calculate`, `display`, and `hide` (`--no-cost`) modes.
3. **Responsiveness**: Cold launch shows cached snapshot in `<100 ms`; time-range and agent filter switches update in `<10 ms` in-memory; large `ccusage` JSON outputs (>1 MB) never deadlock subprocess pipes.
4. **Resilience**: Missing `ccusage` binary shows the friendly onboarding view with working `bunx`/`npx` fallback and custom path picker; CLI timeouts/errors preserve the last valid snapshot with a non-blocking banner.
5. **Visual Parity**: Main Window (6 views + toolbar + slide-over Inspector) and `MenuBarExtra` popover match `docs/DESIGN_SPEC.md` in Light and Dark modes.

### Unit Test Plan (`TokenDeckTests`)
- `CCUsageJSONDecodingTests`: decodes real captured fixtures for `daily/weekly/monthly/session --by-agent --breakdown`, `claude blocks --token-limit max`, `claude daily --instances`, `--no-cost` (omitted cost fields), `unpricedModels` / `estimatedModels`, `cacheCreation1hTokens`, and `tierBreakdowns`.
- `ExecutableResolverTests`: verifies search priority, custom path validation, `bunx`/`npx` fallback construction, and `.missing` state.
- `ProcessRunnerTests`: tests >256 KB stdout payload (no pipe deadlock), stdout/stderr byte cap enforcement, stderr-flooding stub, wrapper with missing `node`, timeout termination, Swift `Task` cancellation terminating child process, and bounded wait when a descendant holds stdout open.
- `DashboardProjectorTests`: verifies `Today`/`7D`/`30D`/`This Month`/`All Time` half-open local intervals (including DST 23h/25h days and fractional-offset zones like `Asia/Kathmandu`), agent slicing from `agents[]`, KPI delta math, cache hit %, `Hide Cost` behavior, model aggregation + provenance priority, and Calendar Contribution Heatmap bucketing.
- `CacheAndCoalescingTests`: verifies atomic disk cache persistence/recovery, generation-counter stale-write rejection, and single-flight coalescing / cancellation on changed `UsageQueryOptions`.

---

## 6. v2.0 Roadmap (Explicitly Out of Scope for v1.0)
- Native Swift streaming JSONL parser (`NativeJSONLProvider` conforming to `UsageDataProvider`) for Claude Code & Codex CLI with bundled offline LiteLLM/`models.dev` pricing snapshot. **Verified upstream invariants to carry into v2.0** (from Codex plan review of `ccusage v20.1.3`):
  - Claude dedup must preserve transcript chain identity & sidechain flag (`main > sidechain`, `totalTokens`, `speedRank`, explicit cache split, recorded cost) and follow iteration -> nested -> scalar cache-write precedence without inventing remainder 5m tokens.
  - Codex parser must prefer `last_token_usage` when cumulative advances (suppressing unchanged heartbeats), handle parent/child fork replay and compaction `token_usage_record` ownership, subtract both `cached_input_tokens` and `cache_write_input_tokens` from ordinary input, and bundle a real Zstandard decoder (Apple `compression.h` does not expose `COMPRESSION_ZSTD`).
  - 5h blocks must use strict `>` 5h rollover, `(actualEndTime - firstEntryTime)` burn rate denominator (nil on single-entry blocks), and strict `> 80%` warning threshold.
- Sparkle signed auto-updates & Homebrew Cask distribution (`brew install --cask tokendeck`).

---

## 7. Codex Plan Review Findings & Resolutions

- **Review run**: Read-only Codex companion task (`job: task-mxiii3hn-8cfbio`, `thread: 01a26374-4f0b-7ca1-812f-9c1d1a923aec`, model `gpt-6.2-astra`, effort `high`, sandbox `read-only`, inspected `ccusage v20.1.3` commit `862b4ba9` and Apple macOS SDK headers).
- **Architectural impact of User v1.0 Scope Decision (CLI-only)**:
  - **Findings #1–#7 (Blocker/High — native Claude dedup, Codex `last_token_usage` & fork/compaction & cache-write overlap & Zstd absence, 5h block boundary/burn-rate math)**: Completely eliminated from v1.0 risk by delegating directly to `ccusage` v20.x CLI (`CCUsageCLIProvider`), while preserving every verified invariant in Section 6 for v2.0.
- **v1.0 Findings Directly Incorporated into `ARCHITECTURE.md`**:
  - **Finding #9 (High — `.app` bundle layout & `Bundle.module`)**: Fixed `scripts/bundle_app.sh` to place the binary at `Contents/MacOS/TokenDeck` with `CFBundleExecutable`, kept `TokenDeckCore` free of runtime `Bundle.module` lookups in v1.0, and added relocated `.app` launch verification.
  - **Finding #10 (High — CLI runner schema & bounded process lifecycle)**: Verified live `ccusage v20.1.3` JSON schemas (including `--no-cost` omitted fields, `claude daily --instances` `projects` dictionary, and `tokenLimitStatus` object), replaced synthetic 7×24 hourly heatmap with real Calendar Contribution Heatmap + 5h Blocks strip, added consistent `--timezone`/`--start-of-week`/`--no-cost` forwarding, concurrent stdout+stderr draining with byte caps, GUI `PATH` injection, and bounded post-cancel reaping.
  - **Finding #8 & #13 (High/Medium — Stale-write guards, debounce starvation, FSEvents safety)**: Added `refreshGeneration` monotonic guards on cache/UI writes, trailing debounce + max flush delay (`2s` / `15s`) so continuous writes cannot starve refreshes, and safe non-capturing `@convention(c)` FSEvents teardown contract.
  - **Finding #11 (Medium — Calendar/DST & captured `now`)**: Standardized single captured `now` + explicit Gregorian `Calendar` + half-open `[start, end)` local intervals + DST/fractional-offset unit tests.
  - **Finding #12 (Medium — Menu-bar reachability & `SMAppService`)**: Added reachability invariant preventing simultaneous Dock + `MenuBarExtra` hiding, singleton `Window` close/reopen rules, and full `SMAppService.mainApp.status` state handling (`.enabled`, `.notRegistered`, `.requiresApproval`, `.notFound`).
