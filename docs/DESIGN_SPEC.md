# TokenDeck — Native macOS SwiftUI Design Specification

## Scheme B · Quiet monochrome Swiss editorial

The current app follows `style.css` and `app.js` from the Scheme B prototype. The original design notes below are retained for historical reference.

| Role | Light | Dark |
| --- | --- | --- |
| Canvas / paper | `#FAFAFA` / `#FFFFFF` | `#0A0A0C` / `#131316` |
| Ink / secondary / muted | `#09090B` / `#52525B` / `#A1A1AA` | `#FAFAFA` / `#A1A1AA` / `#63636B` |
| Axis / data / mid / cache | `#77777F` / `#18181B` / `#A4A4AB` / `#D4D4D8` | `#A1A1AA` / `#F4F4F5` / `#74747C` / `#3F3F46` |
| Line / track / selection | `#E4E4E7` / `#EFEFF1` / `#E3E3E6` | white at 9% / `#232327` / `#343439` |

Use flat paper, 10 pt corners, hairline rules and tabular figures for charts and ledgers. Reserve the status tint for errors and exceeded limits. On macOS 26 and later, custom floating controls use native Liquid Glass alongside native window chrome. On macOS 14–15 they use regular material, a one-pixel specular rim and a subtle shadow.

---

## 1. Brand Identity & App Iconography

- **App Name**: `TokenDeck`
- **Brand Mark (`TokenDeckMark`)**: Isometric 3-layer stacked deck glyph (`32×32` coordinate space):
  - Top diamond (filled): `M3 10 L16 3 L29 10 L16 17 Z`
  - Middle chevron (stroked, `3.3pt`, `.round` join): `M3 14 L16 21 L29 14`
  - Bottom chevron (stroked, `3.3pt`, `.round` join): `M3 20 L16 27 L29 20`
  - **Sizing & Coloring**:
    - Sidebar header brand mark: `30×30pt`, tinted `TDColor.brandAccent` with subtle drop shadow (`#34D399` at `8%` opacity, `y: 1, radius: 4`).
    - Popover header mark: `22×22pt`, tinted `TDColor.brandAccent`.
    - macOS Menu Bar status item: `18×18pt` template rendering (`NSImage.isTemplate = true`, monochrome primary ink).
- **SF Symbols Mapping** (replacing prototype line icons cleanly in SwiftUI):

| Prototype Icon | Usage | Recommended SF Symbol |
|---|---|---|
| `overview` | Sidebar: Overview | `square.grid.2x2` |
| `usage` | Sidebar: Usage & Trends | `chart.bar.xaxis` |
| `models` | Sidebar: Models / Donut header | `square.3.layers.3d` |
| `folder` | Sidebar: Sessions & Projects | `folder` |
| `blocks` | Sidebar: Billing Blocks | `clock.badge.checkmark` / `gauge.with.dots.needle.67percent` |
| `gear` / `settings` | Sidebar & Popover: Settings | `gearshape` |
| `cost` | KPI: Total Cost | `dollarsign.circle` |
| `layers` / `tokens` | KPI: Total Tokens / Popover tag | `cube` / `square.stack.3d.up` |
| `cache` | KPI: Cache Efficiency / Popover tag | `bolt.fill` |
| `clock` | KPI & Popover: Active 5h Block | `clock` |
| `activity` | Heatmap header | `waveform.path.ecg` |
| `agents` | Toolbar Agent Filter | `cpu` / `person.2.wave.2` |
| `calendar` | Page subtitle date range | `calendar` |
| `refresh` | Toolbar & Popover Refresh | `arrow.clockwise` |
| `search` | Sessions Search field | `magnifyingglass` |
| `power` | Popover Quit button | `power` |
| `terminal` | Sidebar Engine / Endnote | `terminal` |
| `check` | Status `OK` pill | `checkmark` |
| `arrow` | Clickable KPI drill-down | `arrow.up.right` |

---

## 2. Color System (Dark & Light Mode Tokens)

Implement as a `TDColor` enum backed by Asset Catalog dynamic Color Sets (or `NSColor(name:dynamicProvider:)`) so every surface and chart adapts automatically to `.preferredColorScheme` (`System`, `Light`, `Dark`).

### 2.1 Surfaces & Chrome

| Semantic SwiftUI Token | CSS Var | Dark Mode | Light Mode | SwiftUI Usage |
|---|---|---|---|---|
| `TDColor.windowBackground` | `--bg` | `#161618` | `#F5F5F7` | Main detail canvas, segmented track fill |
| `TDColor.sidebarBackground` | `--side` | `rgba(28,28,32, 0.80)` | `rgba(236,236,240, 0.82)` | Translucent `NavigationSplitView` sidebar (pair with `.ultraThinMaterial`) |
| `TDColor.toolbarBackground` | `mix(70% bg, 30% card)` | `#18181B` | `#F8F8FA` | Unified top toolbar & table header background |
| `TDColor.cardSurface` | `--card` | `#1E1E22` | `#FFFFFF` | KPI cards, chart cards, settings groups, sidebar status card |
| `TDColor.controlSurface` | `--control` | `#27272C` | `#EFEFF3` | Dropdowns, tag pills, progress tracks, search bar, quiet hover |
| `TDColor.activeSurface` | `--active` | `#2E3035` | `#DDDFE3` | Active sidebar item, active segmented button, table row hover |
| `TDColor.popoverSurface` | `--float` | `rgba(30,31,35, 0.96)` | `rgba(248,248,250, 0.98)` | `MenuBarExtra` popover, Inspector drawer, tooltips, sheets (`.regularMaterial`) |
| `TDColor.activeBlockInset` | `mix(3% green, bg)` | `#171C1B` | `#EEF3F2` | Menu bar popover inset 5h block card |

### 2.2 Borders, Hairlines & Elevation

| Semantic SwiftUI Token | CSS Var | Dark Mode | Light Mode | SwiftUI Usage |
|---|---|---|---|---|
| `TDColor.hairlineBorder` | `--border` | `rgba(255,255,255, 0.08)` | `rgba(0,0,0, 0.08)` | `1pt` stroke on cards, sidebar divider, table rows, toolbar bottom |
| `TDColor.elevatedBorder` | `--grid` | `rgba(255,255,255, 0.11)` | `rgba(0,0,0, 0.11)` | Window/popover/inspector/tooltip outer border, chart gridlines |
| `TDColor.innerHighlight` | `#ffffff03`–`0b` | `rgba(255,255,255, 0.04)` | `rgba(255,255,255, 0.50)` | Subtle top-edge `1pt` inner bevel on cards & active controls |
| `TDColor.shadowPrimary` | `--shadow` | `rgba(0,0,0, 0.33)` `y:14 r:40` | `rgba(41,52,67, 0.11)` `y:14 r:40` | Floating inspector, tooltips, popover elevation |

### 2.3 Typography Inks & Brand Accent

| Semantic SwiftUI Token | CSS Var | Dark Mode | Light Mode | SwiftUI Usage |
|---|---|---|---|---|
| `TDColor.primaryText` | `--ink` | `#F5F5F7` | `#1D1D1F` | Headings, KPI figures, primary labels, active nav text |
| `TDColor.secondaryText` | `--secondary` | `#98989F` | `#6E6E73` | Subtitles, card titles, axis labels, inactive nav items, table headers |
| `TDColor.tertiaryText` | `--tertiary` | `#636369` | `#8E8E93` | Placeholder text, subtle disabled captions |
| `TDColor.brandAccent` | `--accent` | `#7FE7BA` | `#12724E` | Brand mark, active sidebar icon, positive pill text, hover highlight |
| `TDColor.accentSoftFill` | `--soft` | `rgba(52,211,153, 0.10)` | `rgba(16,185,129, 0.10)` | Positive pill fill (`OK`, `Stored`, `est. saved`), Live badge fill, dot halo |

### 2.4 Data Visualization & Semantic Status Palette

| Semantic SwiftUI Token | CSS Var | Dark Mode | Light Mode | Chart / Status Mapping |
|---|---|---|---|---|
| `TDColor.tokenInput` | `--blue` | `#3B82F6` | `#007AFF` | **Input tokens**, Claude Opus 4.6, Claude Code (by-agent), Cost Trend line/area, focus ring |
| `TDColor.tokenOutput` | `--coral` | `#E87954` | `#D95D39` | **Output tokens** |
| `TDColor.tokenCacheRead` | `--green` | `#34D399` | `#10B981` | **Cache Read tokens**, Claude Sonnet 4.5, Codex (by-agent), Live indicator, KPI sparkline, Heatmap ramp, `OK` status |
| `TDColor.tokenCacheWrite` | `--orange` | `#F59E0B` | `#D97706` | **Cache Write tokens** (5m/1h), Claude Haiku 4.5, Budget `RuleMark`, `WARNING` status |
| `TDColor.modelCodex` | `--purple` | `#A58AF2` | `#7C5CE6` *(prototype `#A58AF2`, darkened slightly for Light WCAG AA)* | **GPT-5.2 Codex** model series |
| `TDColor.statusExceeds` | `--danger` | `#EF4444` | `#DC2626` *(prototype `#EF4444`)* | `EXCEEDS LIMIT` status, validation errors |
| `TDColor.warningSoftFill` | `#f59e0b18` | `rgba(245,158,11, 0.10)` | `rgba(217,119,6, 0.12)` | `WARNING` pill background |
| `TDColor.dangerSoftFill` | `#ef444418` | `rgba(239,68,68, 0.10)` | `rgba(220,38,38, 0.10)` | `EXCEEDS LIMIT` pill background |

> **Extensible Model Colors**: Assign deterministic palette rotation (`tokenInput`, `tokenCacheRead`, `modelCodex`, `tokenCacheWrite`, `tokenOutput`, `#06B6D4` Teal) for additional models beyond the top 4.

---

## 3. Typography Scale & Formatting Rules

- **UI Font Family**: Apple system `SF Pro` (`Font.system(size:weight:design:.default)`).
- **Numeric Font Family**: `SF Mono` (`Font.system(size:weight:design:.monospaced).monospacedDigit()`).
  - **Strict Rule**: Apply monospaced tabular digits to **every** USD figure, token count, percentage, duration/countdown, timestamp, date range, keyboard shortcut (`⌘D`), chart axis tick, and numeric table cell.

| Role | Size (pt) | Weight | Design | Tracking | Notes |
|---|---|---|---|---|---|
| Popover Hero Metric | `36` | `.semibold` (`560`) | `.monospaced` | `-1.8` (`-0.07em`) | Line height `1.2`–`1.32`, Today/7D/30D primary cost |
| Billing Block Window Display | `32` | `.semibold` | `.monospaced` | `-1.5` (`-0.06em`) | e.g., `10:00 – 15:00` |
| Page Title (`H1`) | `26` (`24`–`32`) | `.semibold` (`650`) | `.default` | `-0.8` (`-0.035em`) | Top of each main view |
| KPI Card Primary Value | `26` (`21`–`30`) | `.medium` (`550`) | `.monospaced` | `-1.2` (`-0.06em`) | `$142.86`, `84.6M`, `89.4%`, `64%` |
| Inspector Hero Value | `24` | `.semibold` | `.monospaced` | `-0.8` | Total tokens in right-hand drawer |
| Sidebar Brand / Inspector H2 | `20` | `.semibold` (`650`) | `.default` | `-0.7` | `TokenDeck` wordmark & inspector title |
| Donut Center Value | `17` | `.semibold` | `.monospaced` | `-0.8` (`-0.06em`) | Total or hovered model value |
| Card Title (`H2`) / Popover Brand | `15` | `.semibold` (`620`) | `.default` | `-0.25` | Chart card & table card headings |
| Sub-section Heading (`H3`) | `13` | `.semibold` (`620`) | `.default` | `-0.15` | Popover sections, Inspector subsections |
| Body / Default Control | `13` | `.regular` | `.default` | `0` | Settings titles, body copy |
| Sidebar Row / Search Input | `12` | `.regular` (active `.medium`/`560`) | `.default` | `0` | Navigation labels |
| KPI Title / Table Cell / Controls | `11` | `.medium` / `.regular` | `.default` / `.monospaced` | `0` | Toolbar segments, dropdowns, table rows |
| Pills / Tags / Footnotes / Chips | `10` | `.medium` (`550`) | `.default` / `.monospaced` | `0` | Status pills, subtitles, endnotes |
| Section Caps / Table Headers / Axes | `9`–`10` | `.semibold` (`600`) | `.default` / `.monospaced` | `+0.9` (`0.08–0.10em`) | Uppercase `WORKSPACE`, `SYSTEM`, `TODAY'S COST` |

### Number & Unit Formatting Conventions
- **Currency**: `$142.86` (`Locale(identifier: "en_US")`, 2 decimals); when Cost Mode == `Hide Cost`, render `"Hidden"` in secondary ink or switch charts to token counts.
- **Compact Tokens**: `>= 1,000,000` → `84.6M` (1 decimal); `>= 100,000` → `142K` (0 decimals); `>= 1,000` → `12.4K` (1 decimal); `< 1,000` → exact integer.
- **Percentages**: `89.4%` (1 decimal) for efficiency/tooltips; rounded integers (`49%`, `64%`) for compact model shares and block progress.
- **Durations**: `1h 48m left`, `3h 12m elapsed`, `Gap · 4h inactive`, `Just now` / `2s ago` / `3m ago`.

---

## 4. Layout Geometry, Spacing, Radii & Motion

| Dimension / Token | Value | Notes |
|---|---|---|
| Main Window Default Size | `1220 × 780 pt` | Min `900 × 640 pt`; responsive up to `1600+ pt` |
| Sidebar Width | `212 pt` | Min `178 pt`, Max `240 pt`; inner padding `17pt top, 12pt horizontal, 12pt bottom` |
| Unified Toolbar Height | `48 pt` min | Padding `11pt vertical, 14pt horizontal`, item gap `7pt` |
| Main Content Padding | `18 pt` (`16pt` compact) | Vertical gap between cards/sections: `12pt` (Overview) / `14pt` (other views) |
| KPI Bento Grid | 4 equal columns, `9pt` gap | Card min-height `132pt`, padding `12pt` |
| Overview Chart Grid Row 1 | `1.55fr : 1fr` (~61% / 39%), `12pt` gap | Stacked Token Usage (left) + Model Donut (right) |
| Overview Chart Grid Row 2 | `1.22fr : 1fr` (~55% / 45%), `12pt` gap | Cost Trend (left) + Activity Heatmap (right), min-height `186pt` |
| Card Internal Padding | `15 pt` (`14pt` standard, `0pt` for flush table cards) | Header (`pane-title`) bottom margin `12pt` |
| Inspector Slide-Over Drawer | `342 pt` width | Full detail-pane height, padding `18pt`, left `1pt` `elevatedBorder` |
| `MenuBarExtra` Popover Width | `364 pt` fixed | Inner padding `17pt vertical, 18pt horizontal`; footer padding `10pt 15pt` |

### Corner Radii (`TDRadius`)
- Window: `13pt` (macOS native) · Popover: `14pt` · Modal Sheet: `12pt`
- Cards / KPI Tiles: `10pt` · Sidebar Status / Popover Block Inset: `8pt` · Tooltips / Toasts: `7pt`
- Sidebar Rows / Segmented Track / Search Bar: `6pt` · Buttons / Menus / Pills / Tags / Inputs: `5pt`
- Active Segment Thumb / Model Chips: `4pt` · Progress Tracks: `5–6pt` (`3pt` ranked bars, `2pt` heatmap cells) · Live Pill / Toggle Switch: `Capsule`

### Motion & Interaction Polish
- **Standard Timing**: `.easeOut(duration: 0.18)` (approximates `cubic-bezier(0.23, 1, 0.32, 1)`).
- **Tactile Feedback**: Button press scale `0.98`; KPI card hover vertical lift `-2pt` with soft shadow `rgba(0,0,0,0.12) y:4 r:12`; Inspector slides in from trailing edge (`opacity 0→1`, `offset x: 12→0`).
- **Live Pulse**: Green `7pt` dot with `3pt` `accentSoftFill` halo pulsing opacity `1.0 ↔ 0.6` over `3s ease-in-out`.
- **Accessibility**: Respect `@Environment(\.accessibilityReduceMotion)` (disable all pulses/slides/lifts), maintain `2pt` `tokenInput` focus rings with `2pt` offset, and provide full VoiceOver summaries on every chart and KPI card.

---

## 5. Surface 1: Main Window Dashboard (`NavigationSplitView`)

### 5.1 Translucent Sidebar (`212pt`)
1. **Top Brand Lockup**: `TokenDeckMark` (`30×30`) + `"TokenDeck"` (`20pt` semibold), bottom margin `24pt`.
2. **Section `WORKSPACE`** (`9pt` uppercase secondary):
   - `Overview`
   - `Usage & Trends`
   - `Models`
   - `Sessions & Projects`
   - `Billing Blocks` — trailing live pill badge showing active block `%` (e.g. `64%`, `9pt` mono, tinted `accentSoftFill` / `warningSoftFill` / `dangerSoftFill` per status).
3. **Hairline Divider** (`1pt`, `15pt` vertical margin) + **Section `SYSTEM`**:
   - `Settings`
4. **Sidebar Row Styling**: Min height `34pt`, `6pt` radius, `10pt` icon-to-label gap. Selected state uses `activeSurface` fill, `1pt` `hairlineBorder`, `brandAccent` icon tint, and `primaryText` (`560` weight).
5. **Bottom CLI Status Card** (pinned to bottom via `Spacer()`, `cardSurface`, `8pt` radius, `10pt` padding, `1pt` `hairlineBorder`):
   - Row 1: Status dot + state label (`11pt` semibold) on left — green pulsing `"Live"`, amber `"Syncing…"`, or red `"CLI Missing"` — paired with relative age (`"2s ago"` / `"Just now"`, `10pt` mono secondary) on right.
   - Row 2: Terminal icon (`12pt`) + detected CLI version & runner (`"ccusage v20.x"` or `"bunx ccusage"` / `"Not installed"`).
   - Row 3: Agents icon (`12pt`) + active agents dynamically detected from `ccusage` output (e.g., `"Claude Code · Codex"` or `"3 agents"`).

### 5.2 Unified Top Toolbar (`48pt`)
- **Leading**: Native sidebar toggle (`NavigationSplitView` automatic) + **Time Range Segmented Control**: `Today` | `7D` | `30D` | `Month` | `All` | `Custom`.
  - Selecting `Custom` opens a compact modal sheet (`360pt` wide, `12pt` radius) with `Start date` & `End date` `DatePicker`s, inline validation (`end >= start`), `Cancel`, and `Apply range`.
- **Flexible Spacer**
- **Trailing**:
  - **Agent Filter Picker**: `All Agents` + dynamically populated agents discovered from `ccusage --by-agent` output (e.g., `Claude Code`, `Codex`, `OpenCode`, `Gemini`, etc.), with leading `agents` icon.
  - **Cost Mode Picker**: `Cost: Auto` | `Cost: Calculate` | `Cost: Display` | `Hide Cost`.
  - **Refresh Icon Button** (`27×27pt`, `5pt` radius, shortcut `⌘R`, spins subtly while refreshing, triggers toast `"Usage refreshed via ccusage"`).

### 5.3 Standard Page Header (top of every view)
- Left: `H1` view title (`26pt`) + subtitle row (`11pt` secondary): calendar icon + mono date span (e.g. `Dec 5 – Dec 11, 2026`) + `·` + active agent filter (`All agents`). For `Settings`, subtitle is `"Local preferences and system integration"`.
- Right: Capsule `Live` pill (`dot` + `"Live"`, `accentSoftFill`, `1pt` green-18% border). Hidden on `Settings`.

### 5.4 View 1: `Overview`
1. **KPI Bento Row (4 equal-width cards, `9pt` gap, `minHeight: 132pt`)**:
   - **Card 1 — Total Cost**: `cost` icon + `"Total Cost"`, big mono value (`$142.86` or `Hidden`), `20pt`-tall green inline sparkline (hidden when `Hide Cost`), footer delta (`↗ +12.4% vs prev 7d` or `Spend hidden`).
   - **Card 2 — Total Tokens**: `layers` icon + `"Total Tokens"`, big mono value (`84.6M`), `5pt`-tall 4-segment proportional bar (`Input` blue, `Output` coral, `Cache read` green, `Cache write` orange, `2pt` gap) with hover tooltip showing exact 4-way split, footer `"Across 2 active agents"`.
   - **Card 3 — Cache Efficiency**: `cache` icon + `"Cache Efficiency"`, big mono value (`89.4%`), emerald pill (`~$198.40 est. saved`, or `Cache hit rate` when `Hide Cost`), footer `"Cache request hit rate"`.
   - **Card 4 — Active 5h Block** *(interactive button → navigates to `Billing Blocks`)*: `clock` icon + `"Active 5h Block"`, horizontal row with big mono `%` (`64%`) + status pill (`✓ OK` / `WARNING` / `EXCEEDS LIMIT`), `5pt` progress bar, footer countdown (`1h 48m left ↗`), and sub-caption burn rate (`$6.40/hr · 142K/m`).
2. **Primary Charts Row (`1.55fr : 1fr`, `12pt` gap)**:
   - **Left Card — Token usage**: Subtitle `"Token volume by type"`, trailing tiny segmented toggle `Tokens` | `Cost` (locked to `Tokens` when `Hide Cost`), interactive 4-series toggleable legend row (`Input`, `Output`, `Cache read`, `Cache write`), `163pt`-tall stacked bar chart (see §7.1).
   - **Right Card — Model cost breakdown** (or `"Model usage breakdown"` when `Hide Cost`): Subtitle `"Share by model"`, trailing `models` icon, `120×120pt` donut chart with centered total + vertical interactive model legend list (`dot`, `name`, right-aligned `$`/`tok`, right-aligned `%`). Clicking a model row opens the Model Inspector.
3. **Secondary Charts Row (`1.22fr : 1fr`, `12pt` gap)**:
   - **Left Card — Cost trend** (or `"Token trend"`): Subtitle `"Daily spend over time"`, trailing interactive legend button toggling optional `$30` daily budget `RuleMark` (`--- Avg $20.41/d`), `113–123pt`-tall smooth area + line chart (see §7.3).
   - **Right Card — Activity heatmap**: Subtitle `"Daily activity intensity"` (or `"Recent billing block activity"`), trailing `activity` icon, real **Calendar Contribution Heatmap** (weeks × 7 days driven strictly by real `ccusage daily[]` rows) or **Blocks Activity Strip** (`blocks[]`) + `Less [5 swatches] More` scale (see §7.4 — no synthetic 24-hour interpolation).
4. **Footer Endnote**: Terminal icon + `"Powered by ccusage v20.x"` on left; mono `"28 session records"` on right.

### 5.5 View 2: `Usage & Trends`
- **Filter Controls Row**: Leading `Daily` | `Weekly` | `Monthly` segmented picker; trailing `"Group by agent"` label + native macOS `Toggle` (`--by-agent` parity).
- **Full-Width Chart Card**: Heading `"{Granularity} token usage"`, subtitle `"Stacked by token type"` or `"Grouped by coding agent"`, trailing `Tokens` | `Cost` segmented control, legend row, `230pt`-tall stacked bar chart.
- **Usage Ledger Table Card** (`padding: 0`, card title `"Usage ledger"`, sortable column headers with `↑`/`↓` indicator, `35` rows/page pagination bar if needed):
  - Columns: `Period` (mono date), `Agent` (`tag` pill: `Claude` / `Codex` / `Both agents`), `Models` (count button with hover popover listing full model names), `Input` (R), `Output` (R), `Cache create` (R), `Cache read` (R), `Total tokens` (R), `Cost (USD)` (R), `Pricing` (`Stored` emerald pill; `Calculated`/`Estimated`/`Unpriced` neutral tag). *(R = right-aligned mono tabular)*

### 5.6 View 3: `Models`
- **Model Comparison Card**: Heading `"Model comparison"`, subtitle `"Ranked by cost"` / `"Ranked by total tokens"`, trailing `Cost` | `Total Tokens` segmented control.
  - Vertical list of ranked horizontal bars (3-col grid: `Model name` | `14pt`-tall `3pt`-radius progress bar in model color | bold mono `$` or `tok`). Hover shows full cost + token tooltip.
- **Model Analytics Table Card** (clickable rows → opens right-hand **Model Inspector**):
  - Columns: `Model` (color swatch + name), `Input` (R), `Output` (R), `Cache read` (R), `Cache write` (R), `Cache hit` (R: `89.4%` + inline `5pt` green progress bar), `$/1M tok` (R), `Pricing` (provenance pill/tag).

### 5.7 View 4: `Sessions & Projects`
- **Filter Controls Row**: Leading `By Session` | `By Project` segmented control (`--instances` parity); trailing search field (`search` icon, placeholder `"Search sessions"`, `⌘F` keycap hint, live filtering across ID, project name, models, agent).
- **Sessions Table Card** (clickable rows → opens right-hand **Session & Project Inspector**):
  - Columns: `Project / Session ID` (bold project name + `9pt` mono subline showing session ID or `"N sessions"` in By Project mode), `Agent` (tag), `Models` (`model-chip` pill e.g. `Claude Opus 4.6 +2`), `Last active` (R: date + `HH:mm` subline), `Total tokens` (R), `Cost` (R).
- **Right-Hand Slide-Over Inspector Drawer (`342pt` wide, `.regularMaterial` / `popoverSurface`)**:
  - Shared by **Sessions & Projects** and **Models** (plus clicking any model in Overview or Popover).
  - Header: uppercase label (`SESSION & PROJECT INSPECTOR` or `MODEL INSPECTOR`) + close (`×`) icon button (`Esc` closes).
  - Title (`20pt` semibold) + mono subtitle (session ID or agent name).
  - Stacked hairline-separated sections (`12pt` vertical padding):
    1. **Total usage**: `24pt` bold mono tokens + muted `· $cost`.
    2. **Token breakdown**: 4 rows (`Input`, `Output`, `Cache read`, `Cache write`) each with label, mono count, and `5pt` semantic-colored progress bar.
    3. **Context metadata**:
       - Session/Project mode: `Working directory` (mono wrapping path e.g. `~/Developer/tokendeck`) + `Session duration` / `Combined session duration` (`Xh Ym`).
       - Model mode: `Pricing provenance` pill/tag + `Effective cost per million tokens` (`$X.XX`).
    4. **Model mix**: List of models used with right-aligned `%` share.

### 5.8 View 5: `Billing Blocks` (5h Live)
1. **Hero Active 5-Hour Window Card**:
   - Header: pulsing green dot + `"Active 5-hour window"` on left; semantic status pill (`✓ OK` / `WARNING` / `EXCEEDS LIMIT`) on right.
   - Time Row: Left shows `"Window time span"` + `32pt` mono display (`10:00 – 15:00`); Right shows stacked bold mono remaining (`1h 48m left`) + secondary elapsed (`3h 12m elapsed`).
   - **Progress Track with Projection Marker**: `10pt`-tall rounded track colored by status (`green` / `orange` / `danger`), overlaid with a `2pt × 18pt` vertical `primaryText` projection pin at `min(99%, projectedTokens / limit)` with hover tooltip (`Projected 43.1M tokens`).
   - Caption Row: `28.4M / 44.0M tokens` on left, `64%` on right.
   - **3-Column Telemetry Strip** (top `1pt` hairline, `12pt` top padding):
     - `Spend rate`: `$6.40/hr`
     - `Token burn rate`: `142K tok/min`
     - `Projected end`: `43.1M · $31.20`
2. **Historical Blocks & Gaps Card**:
   - Header: `"Historical blocks & gaps"` + subtitle `"Completed windows in the selected period"` + `blocks` icon.
   - Repeating block rows (3-col grid `1.7fr : 1.5fr : auto`, top `1pt` hairline):
     - Col 1: Bold mono date & window (`Dec 10 · 08:00–13:00`) + model list subline (`Claude Opus 4.6 · Claude Sonnet 4.5`).
     - Col 2: Mono caption (`12.0M tok · 136 entries`) + `5pt` green progress bar vs block limit.
     - Col 3: Bold mono block cost (`$21.63`).
   - Between non-contiguous blocks: subtle inset divider bar (`windowBackground`, `4pt` radius, `6pt 9pt` padding, `10pt` secondary text): `Gap · 19h inactive`.

### 5.9 View 6: `Settings` (3 Grouped Cards — v1.0 `ccusage` CLI)
Each card uses `setting-row` layout (leading bold title + secondary subtitle; trailing control; `13pt` vertical padding; `1pt` `hairlineBorder` dividers):
1. **Card 1 — Data source (`ccusage` CLI)**:
   - `Executable mode`: Dropdown (`Auto-detect (ccusage)` | `Custom Path` | `bunx ccusage` | `npx -y ccusage`).
   - `Custom executable path` *(shown when `Custom Path` selected)*: Monospaced `TextField` + `"Browse…"` button.
   - `CLI status & version`: Detected resolved path + version tag (e.g. `ccusage v20.1.3` emerald pill, or red `Not found` pill) + trailing `"Test Connection"` button (shows inline result toast/badge).
   - `Refresh interval`: Segmented/Dropdown (`30s` | `1m` | `5m` | `Manual`).
2. **Card 2 — CLI options & limits**:
   - `Offline mode (--offline)`: Native `Toggle` (`Use ccusage bundled offline pricing snapshots without network calls`).
   - `Default cost mode (--mode)`: Dropdown (`Auto` | `Calculate` | `Display` | `Hide Cost`).
   - `5h block token limit (--token-limit)`: Numeric `TextField` (`128pt` wide, mono, positive integer validation; `0`/blank uses `ccusage` historical max).
3. **Card 3 — Menu bar & system**:
   - `Menu bar label`: Live inline preview (`layers` icon + rendered status text) + Dropdown (`Cost & block` | `Icon Only` | `Today Cost` | `5h Block %`).
   - `Launch at login`: Native `Toggle` (`SMAppService.mainApp`).
   - `Global shortcut`: Shortcut recorder / keycap tag (`⌥⌘T`).
   - `Appearance`: Segmented picker (`System` | `Light` | `Dark`).

---

## 6. Surface 2: Menu Bar Popover (`MenuBarExtra(.window)`)

### 6.1 Menu Bar Status Item (`MenuBarExtra` Label)
- Displays `TokenDeckMark` (`18×18` template) + optional monospaced label driven by Settings:
  - `Cost & block` *(default)*: `$18.42 · 64%` *(falls back to `64%` when `Hide Cost`)*
  - `Today Cost`: `$18.42` *(falls back to `64%` when `Hide Cost`)*
  - `5h Block %`: `64%`
  - `Icon Only`: glyph only

### 6.2 Popover Panel Anatomy (`364pt` Fixed Width)
1. **Header Row** (`padding-bottom: 14pt`, bottom `1pt` `hairlineBorder`):
   - Left: `TokenDeckMark` (`22×22`) + `"TokenDeck"` (`15pt` semibold).
   - Middle: Tiny segmented range switcher (`Today` | `7D` | `30D`, `10pt`).
   - Right: Compact agent picker (`All` | `Claude` | `Codex`).
2. **Hero Metric Strip** (`padding: 16pt 0 13pt`):
   - Uppercase section label (`10pt`): `"TODAY'S COST"` / `"7-DAY COST"` / `"30-DAY COST"` (switches to `"… TOKENS"` if `Hide Cost`).
   - Hero value: `36pt` mono tabular (`$18.42` or `11.4M`).
   - Metadata badge row (`7pt` gap): two compact `controlSurface` tags (`tokens` icon + `11.4M tok`; `cache` icon + `91.2% cache`).
3. **Active 5h Block Inset Card** *(clickable → opens Main Window to `Billing Blocks`)*:
   - `activeBlockInset` background, `1pt` `hairlineBorder`, `8pt` radius, `11pt` padding.
   - Row 1: `clock` icon + `"Active 5h block"` (`13pt` semibold) on left; semantic status pill (`✓ OK`) on right.
   - Row 2 (`7pt` top margin): bold mono `64%` on left; secondary mono `1h 48m left` on right.
   - Row 3: `5pt` progress bar (`9pt` top, `6pt` bottom margin).
   - Row 4: `10pt` mono secondary burn rate (`$6.40/hr · 142K tok/m`).
4. **Last 7 Days Mini Chart Section** (`18–20pt` top margin):
   - Header: `"Last 7 days"` (`13pt` semibold) on left; mono 7-day total (`$142.86`) on right.
   - `68pt`-tall mini stacked bar chart (`Mon`–`Sun`, hover tooltip showing day, cost, and tokens).
5. **Top Models Section** (`18–20pt` top margin):
   - Header: `"Top models"` (`13pt` semibold) on left; `"Cost share"` (or `"Tokens"`) secondary caption on right.
   - Top 4 model rows (`9pt` vertical spacing): each row has interactive header (`7pt` color dot, model name, mono `$`, mono `%`) stacked `5pt` above a `3pt`-tall `railbar` progress track in the model's semantic color. Clicking a row opens the Main Window with that Model Inspector active.
6. **Footer Action Bar** (top `1pt` `hairlineBorder`, `10pt 15pt` padding):
   - Leading: `5pt` green status dot + mono age (`2s ago`) + Refresh icon button (`23×24pt`).
   - Flexible `Spacer()`
   - Trailing: `"Open Dashboard ⌘D"` button (`controlSurface`, `1pt` border, `5pt` radius) + Settings gear icon button (`⌘,`) + hairline divider + Quit power icon button (`⌘Q`).

---

## 7. Swift Charts Implementation Specifications

All charts use Apple's native **`Swift Charts`** (`import Charts`, macOS 14.0+) with zero third-party charting dependencies.

### 7.1 Stacked Token / Cost Bar Chart (`Overview` & `Usage & Trends`)
- **Mark**: `BarMark(x: .value("Period", bucket.label), y: .value("Amount", slice.value))` stacked via `.foregroundStyle(by: .value("Series", slice.series))`.
- **Corner Radius**: `1.5pt` subtle rounding (matches SVG `rx=".6"`).
- **Real-Data Bucketing (`ccusage --json` fidelity)**:
  - `Daily` / `Weekly` / `Monthly`: 1 bar per real `ccusage` period row (`daily[]`, `weekly[]`, `monthly[]`), X-axis stride thinned to max ~7–9 labels. Do **not** fabricate synthetic sub-day hourly bars from daily totals.
  - When `Today` is selected on `Overview`: render either the single daily bar or real `blocks[]` windows overlapping today (if present) so every plotted value maps 1:1 to `ccusage` JSON.
- **Series & Colors**:
  - Default (`byAgent == false`): `Input` (`tokenInput`), `Output` (`tokenOutput`), `Cache read` (`tokenCacheRead`), `Cache write` (`tokenCacheWrite`). Legend buttons toggle individual series visibility in-place.
  - Agent mode (`byAgent == true`): Dynamically colored per active agent from `ccusage --by-agent` (`Claude Code` → `tokenInput`, `Codex` → `tokenCacheRead`, additional agents cycle deterministic palette).
- **Axes & Grid**: 4 horizontal dashed gridlines (`StrokeStyle(lineWidth: 1, dash: [2, 4])`, `elevatedBorder`), Y-axis leading compact labels (`$0`, `$10` or `0`, `10M`), `9pt` mono `secondaryText`.
- **Interaction**: `.chartXSelection(value: $selectedBucket)` draws a vertical dashed crosshair `RuleMark` (`dash: [2, 3]`, `secondaryText`) + floating `.regularMaterial` tooltip card (`7pt` radius, `10pt` mono) listing period label and each series' exact value.
- **Heights**: `163pt` (`Overview`), `230pt` (`Usage & Trends`), `68pt` (`Popover` mini chart: 7 daily bars, no Y-axis, `8pt` weekday labels `Mon`–`Sun`).

### 7.2 Model Cost / Token Donut (`Overview`)
- **Mark**: `SectorMark(angle: .value("Share", model.metric), innerRadius: .ratio(0.68), angularInset: 1.5)` (`120×120pt` frame).
- **Colors**: Model semantic colors (`tokenInput`, `tokenCacheRead`, `modelCodex`, `tokenCacheWrite`).
- **Center Overlay (`.chartBackground`)**: Displays `17pt` bold mono total (`$142.86` or `84.6M`) over `9pt` caption (`"Total cost"` / `"Total tokens"`).
- **Interaction**: `.chartAngleSelection(value: $hoveredAngle)` + synced hover on legend rows slightly expands `outerRadius` (`+2pt` / thicker ring) and dynamically updates center overlay to the hovered model's value & name.

### 7.3 Daily Cost / Token Trend (`Overview`)
- **Marks**:
  1. `AreaMark` with `.interpolationMethod(.catmullRom)` and vertical `LinearGradient` (`tokenInput.opacity(0.30)` → `tokenInput.opacity(0.015)`).
  2. `LineMark` with `.interpolationMethod(.catmullRom)`, `lineStyle: StrokeStyle(lineWidth: 2.3)`, `tokenInput`.
  3. `PointMark` (`symbolSize: 20`, `tokenInput`) at each bucket.
  4. Average `RuleMark(y: .value("Average", mean))` — dashed `StrokeStyle(lineWidth: 1, dash: [4, 4])`, `secondaryText.opacity(0.7)`.
  5. Optional Budget `RuleMark(y: .value("Budget", dailyBudget))` — dashed `StrokeStyle(lineWidth: 1, dash: [3, 3])`, `tokenCacheWrite` (toggled by clicking the `"--- Avg $XX/d"` legend button in the card header; hidden when `Hide Cost`).
- **Axes & Interaction**: 3 horizontal dashed gridlines, max 5 X-axis date ticks, `.chartXSelection(value:)` tooltip showing Date, Cost, and Total Tokens. Height: `113–123pt`.

### 7.4 Activity Heatmap (`Overview` — Real `ccusage` Data Only)
Because `ccusage --json` emits daily aggregates (`daily[]`) and 5-hour billing windows (`blocks[]`) rather than 24-hour per-day bins, v1.0 renders **100% real data** with zero synthetic hourly interpolation:
- **Primary Layout — Calendar Contribution Heatmap (`daily[]`, last 12–16 weeks)**:
  - **Mark**: `RectangleMark` (or SwiftUI `Grid` of `7 rows [Mon–Sun] × N week columns`, rounded `2pt` square cells with `3pt` gap).
  - **Color Scale**: Interpolate `controlSurface` → `tokenCacheRead` from `7%` to `99%` intensity based on `day.totalTokens / maxDayTokens` (zero-activity days stay `controlSurface`).
  - **Labels**: Leading weekday ticks (`Mo`, `We`, `Fr`), top/bottom month abbreviations (`Oct`, `Nov`, `Dec` in `8–9pt` mono), trailing `Less [5 opacity steps: 0.12, 0.28, 0.50, 0.75, 1.0] More`.
  - **Interaction**: Hovering any day cell displays floating tooltip (`Dec 10, 2026` / `16.2M tokens · $29.23`).
- **Fallback / Compact Alternative — Blocks Activity Strip (`blocks[]`)**:
  - When viewing `Today` or narrow periods, can optionally toggle/display recent 5-hour billing block intensity tiles driven directly by `blocks[].totalTokens`.

### 7.5 KPI Micro-Sparkline (`Overview` Total Cost Card)
- **Mark**: `LineMark` (`1.7pt` stroke, `tokenCacheRead`, round join), `.chartXAxis(.hidden)`, `.chartYAxis(.hidden)`, height `20pt`, non-interactive decorative indicator.

---

## 8. Global Keyboard Shortcuts & Edge-Case Behavior

### Keyboard Shortcuts
| Shortcut | Action |
|---|---|
| `⌘R` | Refresh local usage logs & reset relative timestamp to `"Just now"` |
| `⌘D` | Open / bring Main Dashboard window to front |
| `⌘F` | Jump to `Sessions & Projects` and focus Search field |
| `⌘,` | Open `Settings` view in Main Dashboard |
| `⌥⌘T` | Toggle Dashboard window visibility (global shortcut via Settings) |
| `⌘Q` | Quit TokenDeck |
| `Esc` | Dismiss active tooltip, close Inspector drawer, or close modal sheet |

### State & Edge-Case Contract
- **`ccusage` Not Found / Onboarding State** *(graceful full-pane card in Main Window + compact banner in Popover)*:
  - Centered card (`maxWidth: 460pt`, `cardSurface`, `10pt` radius, `24pt` padding, `1pt` `hairlineBorder`) with `terminal` icon (`28pt`, `brandAccent`), title `"ccusage CLI not found"`, concise subtitle (`"TokenDeck reads local AI coding usage via the open-source ccusage CLI."`), monospaced copyable install command strip (`npm i -g ccusage` or `brew install ryoppippi/tap/ccusage` with one-click Copy button + checkmark feedback), and primary action row: `"Retry Detection"` (`brandAccent` tint), `"Use bunx / npx Fallback"`, and `"Configure Path in Settings…"`.
  - In `MenuBarExtra` popover: compact inset warning strip (`warningSoftFill`) with `"ccusage not found"` + `"Setup…"` button opening Main Window onboarding.
- **`Hide Cost` Mode**: Automatically hides USD values across KPI cards (`"Hidden"` / `"Spend hidden"`), switches Overview Donut & Trend and Popover Hero/7D/Top Models from Cost to Tokens, locks unit toggles to `Tokens`, hides Budget `RuleMark`, and switches Menu Bar label from `$ Today` to `5h Block %`.
- **Empty States**: Centered `30pt`-padded secondary message (`"No usage in this period."`, `"No matching sessions. Change your search or time range."`, `"No completed blocks in this period."`).
- **Pricing Provenance Badges**:
  - `Stored` → Emerald pill (`accentSoftFill` / `brandAccent`)
  - `Calculated` / `Estimated` / `Unpriced` → Neutral tag (`controlSurface` / `secondaryText`)
- **5h Block Limit Status Thresholds**:
  - `OK` (`tokenCacheRead` + checkmark): `currentTokens <= limit && projectedTokens <= limit`
  - `WARNING` (`tokenCacheWrite`): `currentTokens <= limit && projectedTokens > limit`
  - `EXCEEDS LIMIT` (`statusExceeds`): `currentTokens > limit`
