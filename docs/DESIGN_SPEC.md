# TokenStats Design Specification

TokenStats follows a **Modern Minimalist** macOS design language: quiet porcelain (Light) and obsidian (Dark) surfaces, crisp tabular numerals, a single restrained cobalt accent, and adaptive **macOS 26 Liquid Glass** icon and chrome that degrades cleanly to system materials on macOS 14–15.

## 1. Visual Language & Color System

All colors are defined centrally in [DesignTokens.swift](../Sources/TokenStats/Theme/DesignTokens.swift) (`TDColor`) as adaptive sRGB Light / Dark pairs:

| Token | Light Mode | Dark Mode | Role |
| --- | --- | --- | --- |
| `canvas` | `#F7F7F9` | `#111215` | Main window background |
| `sidebar` | `#F1F2F6` (78%) | `#16171C` (80%) | Translucent navigation sidebar over `.regularMaterial` |
| `surface` | `#FFFFFF` | `#181A20` | Elevated content panels & cards |
| `ink` | `#111318` | `#F3F4F6` | Primary text & metric readouts |
| `secondary` | `#646A78` | `#949AA8` | Labels, metadata, axis ticks |
| `tertiary` | `#989EAA` | `#5E6472` | Idle status dot, muted captions |
| `accent` | `#3451D1` | `#6E8BFF` | Cobalt primary accent (cost line, active nav, top model, actions) |
| `tint` | `#3451D1` (9%) | `#6E8BFF` (14%) | Selected sidebar item fill |
| `bar` | `#D8DCE6` | `#2D313D` | Default token volume bar fill |
| `cache` | `#EBEEF5` | `#22252F` | Cached token fill / secondary bar |
| `track` | `#F1F2F6` | `#22252F` | Progress bar / gauge background track |
| `slate` | `#AAB1C0` | `#555E73` | Hover-highlighted bar in composite mode & secondary agent |
| `grid` | `#0F172A` (6%) | `#FFFFFF` (6%) | Chart gridlines & metric dividers |
| `border` | `#0F172A` (6%) | `#FFFFFF` (7%) | 1 pt card & glass pill borders |
| `glass` | `#FFFFFF` (84%) | `#1C1E25` (87%) | Glass pill & floating popover/inspector base |
| `warning` | `#B84A39` | `#E57368` | Sync errors, pricing warnings |

### Model & Agent Color Ramps
- **Model distribution (`TDColor.modelRamp`)**: 6-step monochromatic cobalt-to-neutral ramp starting at `accent` (`#3451D1` / `#6E8BFF`) and stepping smoothly down through muted periwinkle/slate shades into `bar`, keeping focus on top consumers without rainbow clutter.
- **Grouped agents (`TDColor.agent`)**: `[accent, slate, bar, cache]` with `tertiary` for any unattributed `"Other"` remainder.

### Adaptive Liquid Glass (`TDGlass.swift`)
- On **macOS 26+**, floating toolbars, filter pills, and hover tooltips wrap inside `GlassEffectContainer` (`TDGlassContainer`) and apply `.glassEffect(.regular / .regular.interactive(), in: shape)`.
- On **macOS 14–15**, `tdGlass` falls back to `tdGlassSurface` (`TDColor.glass` + `.regularMaterial` + hairline `TDColor.border`), maintaining identical contrast and geometry.

## 2. Typography & Numeric Discipline

- **System SF Pro** throughout (`MainWindowView` applies `.monospacedDigit()` globally so numbers align cleanly across KPI strips, tables, hover readouts, and menu bar items).
- **Page title**: `23 pt Bold`, tracking `-0.6`.
- **Metric readouts**: Large tabular `.readout()` display figures (34 pt in the menu bar popover hero; adaptive minimum scale `0.72` in the overview strip).
- **Compact formatting (`TDFormat`)**:
  - Tokens scale cleanly (`K`, `M`, `B`).
  - Currency adapts to active locale (`$12.40`, axis ticks omit redundant cents).
  - Unpriced values display an explicit muted label rather than misleading `$0.00`.

## 3. App Icon & Menu Bar Mark

- **App Icon (Variant B — `Resources/AppIcon.icon`)**: Layered macOS 26 Icon Composer bundle compiled with `actool` into `Assets.car` + `AppIcon.icns`:
  - Background: Subtle vertical porcelain gradient (Light) / deep obsidian gradient (Dark).
  - Layer group 1 (`Token usage`): Three ascending rounded glass bars (`bar-1.svg`, `bar-2.svg`, `bar-3.svg`) with individual lighting, specular highlights, and 25% translucency.
  - Layer group 2 (`Cost trend`): Elevated smooth cobalt trend curve (`trend-curve.svg`) in `#3451D1` (Light) / `#6E8BFF` (Dark) with stronger drop shadow and 8% translucency.
- **Menu Bar Mark (`TokenStatsMark`)**: Crisp 18 × 18 pt monochrome template vector (`NSImage.isTemplate = true`) echoing the 3 ascending bars and curved cost trendline, automatically adapting to light/dark macOS menu bars.

## 4. Window Chrome & Navigation

- **Default Window Size**: `1140 × 720 pt` (minimum content width `780 pt`, minimum height `640 pt`), unified seamless toolbar (`windowToolbarStyle(.unified(showsTitle: false))`, hidden toolbar background).
- **Left Sidebar (`192 pt`)**:
  - Top brand lockup (`TokenStats` mark + semibold wordmark).
  - Four primary pages: **Overview**, **Trends**, **Models**, **Sessions**.
  - Pinned bottom **Settings** button and compact live engine status (`ccusage · Just synced` / relative age / warning dot, refreshed every 30 s).
- **Header Bar (`HeaderBarLayout`)**: Places the page title on the leading edge and Liquid Glass filter/refresh controls on the trailing edge, gracefully wrapping to two rows on narrower windows.
- **Trailing Inspector (`InspectorView`)**: Native SwiftUI `.inspector` column (`320–380 pt`) with glass card styling, selectable text, `Esc` dismissal, and detailed token/cost/tier breakdowns for any clicked model, session, or project.

## 5. Views & Interaction Patterns

### Overview (`OverviewView`)
1. **Metric Strip (`MetricStrip`)**:
   - **Cost visible (4 columns)**: `Total cost` (with vs. prior period delta), `Total tokens` (with cache hit % and estimated cache savings), `Daily average` (with active days and peak day cost), and `Tokens per day` (with active days and peak day tokens). Automatically wraps to a balanced `2 × 2` grid with centered 1 pt dividers below `680 pt`.
   - **Hide Cost mode (3 columns)**: `Total tokens`, `Cache hit` (with cached token volume), and `Tokens per day`.
2. **Usage Over Time (`UsageChart`, 159 pt)**:
   - Dual-axis composite chart: neutral rounded bars for token volume (leading Y-axis) + smooth monotone cobalt curve with soft vertical gradient fill for cost (trailing Y-axis).
   - Includes a dashed cobalt daily average `RuleMark` (on daily granularity), vertical hover crosshair, peak marker dot, and edge-clamped Liquid Glass `HoverPill`.
   - Automatically switches from daily to weekly buckets when the selected range exceeds 90 days.
3. **Top Models (`ModelRanking`)**: Top 5 models ranked by tokens by default, with an inline **Tokens / Cost** toggle in `RankingHeader` and a one-click pricing sync cue if unpriced models are present.

### Trends (`TrendsView`)
- **Granularity selector**: Day / Week / Month (`Granularity`).
- **Group by agent toggle** (visible when multiple coding agents exist and no single agent filter is active): Switches the 180 pt `UsageChart` into stacked per-agent bars (colored via `TDColor.agent`) and expands the **Usage ledger** below with an `Agent` column.
- **Sortable Usage Ledger**: Date, optional Agent, Input / Output, Cached, Cache hit, Tokens, and Cost.

### Models (`ModelsView`)
- **Model distribution panel**: Horizontal gauge bars (`TDColor.modelRamp`) showing up to 7 rows at once (scrollable if more), synchronized with the global Token-first / Cost ranking toggle. Clicking any bar opens the trailing `InspectorView`.
- **Model details ledger**: Sortable breakdown by Model, Share, Cache hit, Input / Output, Tokens, and Cost (keeping fully unpriced models cleanly ordered at the bottom when sorting by cost).

### Sessions & Projects (`SessionsView`)
- Segmented switcher between **By Session** and **By Project**.
- Inline search field (`⌘F` focuses from anywhere in the app) with clear button and accent focus ring.
- Sortable `Ledger` opening the trailing `InspectorView` with active days, date span, `TokenMix` bar, and expandable per-model / service-tier disclosures.

### Settings (`SettingsView`)
Accessible both inline in the sidebar and via `⌘,` (`Settings` scene, `620 × 560 pt`), organized into three crisp grouped panels:
1. **Cost and budget**: Cost mode (`Auto` / `Calculate` / `Display` / `Hide Cost`), inline-editable Daily budget with today's utilization %, Offline mode (`--offline`), and **Pricing & models** sync status & button.
2. **Appearance and language**: Appearance (`Light` / `Dark` / `System`) and Language (`简体中文` / `English` / `System`).
3. **System**:
   - **Menu bar label (`MenuBarLabelSetting`)**: Live-preview selector for all 7 `MenuBarLabelStyle` options (`Icon only`, `Today's cost`, `Today's tokens`, `Cache hit`, `Cost & tokens`, `Tokens & cache`, `Cost & cache`). When **Hide Cost** is active, cost slots cleanly fall back to tokens without duplicating values or overwriting the saved preference.
   - Refresh interval (`30s` / `1m` / `5m` / `Manual`).
   - **Show menu bar item** and **Menu Bar Only / Hide Dock Icon** toggles (guarding against hiding both surfaces simultaneously).
   - **Launch at login** (`SMAppService.mainApp`) with explicit status messaging and approval shortcut.
   - **Engine** status showing bundled `ccusage` version and retry action on failure.

### Menu Bar Popover (`MenuBarPopoverView`, 328 pt)
- Independent **Today / 7D / 30D** segmented switcher.
- Hero metric readout (Cost or Tokens depending on Cost mode) + Cache hit badge and active agent pill.
- **Last 7 days** mini dual-series chart (`MenuWeekChart`): 7 token bars overlaid with a cobalt cost polyline and interactive hover pill.
- **Popular models**: Top 3 models; clicking a row opens the main window straight to **Models** with that model selected in the inspector.
- Compact footer with **Open window (`⌘D`)**, **Refresh (`⌘R`)**, **Settings**, and **Quit**.

## 6. Accessibility & Localization

- Metric cells combine title, readout, and note into unified VoiceOver elements (`accessibilityElement(children: .combine)`).
- Charts expose per-bar / per-point `accessibilityLabel` and `accessibilityValue` readouts; decorative overlays are hidden from assistive technologies.
- Full keyboard support (`⌘R`, `⌘D`, `⌘F`, `⌘,`, `Esc`, `⌘Q`) and complete `en` / `zh-Hans` localization across every label, chart readout, inspector field, and error message.
