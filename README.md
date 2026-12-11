# TokenDeck

A native macOS dashboard and menu bar monitor for local AI coding usage, powered by `ccusage`.

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-555555) ![Swift 6](https://img.shields.io/badge/Swift-6-F05138) ![MIT License](https://img.shields.io/badge/license-MIT-12724E)

## Features

- **Overview** shows spend, token volume, cache efficiency, model share, daily activity, and the active Claude billing block.
- **Usage & Trends** groups daily, weekly, or monthly usage by token type or coding agent and includes a sortable usage ledger.
- **Models** compares usage and pricing provenance. **Sessions & Projects** provides searchable records and inspectors with token, model, and service-tier breakdowns where available.
- **Billing Blocks** tracks five-hour windows, burn rate, projected usage, historical blocks, and gaps. **Settings** controls the executable, polling, cost display, menu bar, Dock, and login behavior.
- The menu bar popover has its own Today, 7D, and 30D ranges, a seven-day chart, and links to billing and model details. System, Light, and Dark appearances are available.
- Offline pricing is enabled by default. Token-only mode hides spend throughout the dashboard and menu bar.

## 中文简介

TokenDeck 是一款原生 macOS 用量仪表盘，通过本机的 `ccusage` 汇总多个 AI 编程工具的令牌用量、费用及缓存命中率。可以在菜单栏查看今天的用量和 Claude 五小时计费窗口，也可以打开主窗口按日期、模型、会话或项目查看明细。默认使用离线价格数据。

## Requirements

- macOS 14 Sonoma or later.
- Xcode 16 or later with a Swift 6 toolchain to build from source.
- A local `ccusage` installation with multi-section JSON reporting (developed against v20). Install it through npm, Bun, or Homebrew. Auto-detection also searches for the `bunx` and `npx` runners. For fully offline use, install the CLI or populate the runner’s package cache first.

```sh
npm i -g ccusage
# or
bun i -g ccusage
# or, with the ccusage formula available
brew install ccusage
```

## Quick start

From the repository root, run the development executable or build a Finder-launchable app.

```sh
swift run TokenDeck
```

```sh
./scripts/bundle_app.sh
open build/TokenDeck.app
```

The bundler builds for the host architecture (pass `--universal` for an arm64 + x86_64 binary; it fails if either slice is missing). It packages the icon and metadata, then ad-hoc signs and verifies the bundle. Pass `--regen-icon` to redraw the icon. Use the bundled app for Launch at Login.

## Architecture

```text
local agent logs → ccusage CLI → RawUsagePayload → DashboardProjector → SwiftUI + Charts
                                     ↕                    ↑
                              SnapshotDiskCache       UI filters
```

`TokenDeckCore` resolves the CLI, runs reports, decodes JSON, coalesces refreshes, caches the last successful payload, and projects records into display data. `TokenDeck` owns window and menu bar lifecycle, preferences, and UI state. Range, agent, search, and granularity changes project the cached payload in memory. The dashboard retains the last successful snapshot if a later refresh fails.

[Architecture](docs/ARCHITECTURE.md) · [Design specification](docs/DESIGN_SPEC.md)

## Screenshots

Planned screenshot locations are listed here until captures are available.

| Surface | Placeholder path |
| --- | --- |
| Overview, dark | `docs/screenshots/overview-dark.png` |
| Overview, light | `docs/screenshots/overview-light.png` |
| Menu bar popover | `docs/screenshots/menu-bar.png` |

## Keyboard shortcuts

| Shortcut | Action |
| --- | --- |
| `⌘R` | Refresh usage |
| `⌘D` | Open or focus the dashboard |
| `⌘F` | Open Sessions & Projects and focus search |
| `⌘,` | Open dashboard settings |
| `Esc` | Close the inspector, date sheet, or active chart selection |
| `⌘Q` | Quit |
| `⌥⌘T` | Reserved global shortcut, displayed in Settings only |

## Development

```sh
swift build
swift build -c release
swift test
```

The standard suite uses local fixtures and subprocess stubs. To exercise an installed CLI against your local usage history, run `TOKENDECK_REAL_SMOKE=1 swift test --filter RealCCUsageSmokeTests`.

## Privacy

Usage processing and snapshot storage are local. TokenDeck has no telemetry or account requirement. Its raw snapshot cache is at `~/Library/Caches/TokenDeck/snapshot_cache_v1.json`. Offline mode passes `--offline` to ccusage for pricing. Package runners may contact their registries to obtain a missing CLI package.

## Roadmap

Version 2 is planned to add a native Swift engine for reading agent JSONL logs and a bundled pricing snapshot behind the existing provider interface.

## License

TokenDeck is released under the [MIT License](LICENSE).

## Acknowledgements

Usage parsing, pricing, and multi-agent reports are provided by [ccusage](https://github.com/ryoppippi/ccusage).
