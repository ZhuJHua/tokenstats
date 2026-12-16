# TokenStats

A native macOS dashboard and menu bar monitor for local AI coding usage, powered by `ccusage`.

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-555555) ![Swift 6](https://img.shields.io/badge/Swift-6-F05138) ![MIT License](https://img.shields.io/badge/license-MIT-12724E)

## Features

- **Overview** shows total spend, token volume, cache efficiency, daily average with active days and peak, usage charts, and model rankings.
- **Usage & Trends** plots token volume and cost together by day, week, or month, supports grouping by coding agent, and includes a sortable usage ledger.
- **Models** ranks by tokens by default. Switch to cost in Overview or Models to update both rankings, the menu bar, and grouped agent bars.
- **Sessions & Projects** provides searchable records and inspectors with token, model, and service-tier breakdowns where available. **Settings** controls polling, cost display, daily budget, menu bar, Dock, and login behavior.
- **Settings → System → Menu bar label** previews seven styles live. Show the icon alone, today’s cost, today’s tokens, cache hit rate, or any pair of those metrics. Hide Cost replaces cost with tokens without changing your selection or repeating the token count.
- The menu bar popover has its own Today, 7D, and 30D ranges, a seven-day chart, and top-model shortcuts. System, Light, and Dark appearances are available.
- **Settings → Cost and budget → Refresh pricing & models** downloads the LiteLLM and models.dev catalogs on demand. TokenStats adds prices only for models that ccusage reports as unpriced. Your own `ccusage.json` overrides take priority.
- The CLI uses offline pricing by default. If costs are enabled and a report contains unpriced models, TokenStats attempts one automatic sync per launch while either pricing source is missing. A manual refresh counts as that attempt. If one source fails, its cached prices are retained. Token-only mode hides spend throughout the dashboard and menu bar.

## 中文简介

TokenStats 是一款原生 macOS 用量仪表盘，通过内置的 `ccusage` 汇总多个 AI 编程工具的令牌用量、费用、日均消耗及缓存命中率。可以在菜单栏快速查看今日、近 7 天或近 30 天用量与热门模型，也可以打开主窗口在概览、趋势、模型分布与会话页面按日期、模型、会话或项目查看明细。默认使用离线价格数据。

在「设置 → 系统 → 菜单栏显示内容」中可实时预览七种样式。可以仅显示图标，也可以单独显示今日费用、今日 Token 数或缓存命中率，或任选两项组合显示。启用「隐藏费用」后，菜单栏会用 Token 数代替费用，自动避免重复显示，并保留原来的样式选择。

在「设置」的「费用与预算」中点击「刷新价格表与模型」，即可从 LiteLLM 和 models.dev 同步价格。TokenStats 只为 ccusage 缺少价格的模型补充报价，优先保留用户在 `ccusage.json` 中设置的价格。价格更新后会立即重新计算用量，单个来源出错时会保留该来源的旧价格，并更新成功的来源。启用费用显示后，如果报告中有未定价模型且本地缺少任一来源的价格表，应用会在每次启动后自动尝试同步一次。手动刷新也算作本次尝试。

## Requirements / 系统要求

- Apple Silicon (`arm64`), macOS 14 Sonoma or later. TokenStats.app includes native `ccusage v20.1.3` and needs no separate CLI, Node.js, or Bun installation.
- Building from source requires Xcode 16 or later with Swift 6.

需要搭载 Apple Silicon（`arm64`）的 Mac 和 macOS 14 或更高版本。应用内置原生 `ccusage v20.1.3`，无需另装命令行工具、Node.js 或 Bun。从源码构建需要 Xcode 16 或更高版本及 Swift 6。

## Quick start / 快速开始

Run these commands from the repository root. 在仓库根目录执行以下命令。

```sh
git clone https://github.com/ZhuJHua/TokenStats.git
cd TokenStats
./scripts/bundle_app.sh
open build/TokenStats.app
```

The bundler fetches the pinned macOS arm64 package from npm and verifies SHA-256 checksums for both the archive and executable. It reuses the verified copy in `build/vendor/` offline. No CLI binaries are committed. The script signs the CLI first and the app last, then verifies the bundle. Signing is ad hoc by default. Set `CODESIGN_IDENTITY` for hardened runtime and timestamped signing. With Xcode installed, the bundler compiles `Resources/AppIcon.icon` for Liquid Glass and earlier macOS versions. Pass `--regen-icon` to refresh the checked-in `Resources/AppIcon.icns` used for builds with only Command Line Tools.

TokenStats.app uses only its bundled arm64 `ccusage`. Check the engine version or retry a failed refresh in **Settings → System → Engine**. Unbundled development runs (`swift run TokenStats`) look first in `build/vendor/ccusage-*/ccusage`, then in common installation directories and the login shell’s PATH. Use the packaged app for Launch at Login.

首次打包时，脚本会从 npm 下载指定版本，分别校验压缩包和可执行文件的 SHA-256，再依次签名命令行工具与应用并验证签名。后续可离线复用 `build/vendor/` 中通过校验的缓存，仓库不提交命令行工具二进制文件。

TokenStats.app 仅使用内置的 arm64 版 `ccusage`。在「设置 → 系统 → 引擎」中可查看版本，刷新失败时可点击「重试」。仅在开发时直接运行未打包的程序（如 `swift run TokenStats`）时，才会先查找 `build/vendor/ccusage-*/ccusage`，再查找常用安装目录和登录 Shell 的 PATH。

## Architecture

```text
local agent logs → ccusage CLI → RawUsagePayload → DashboardProjector → SwiftUI + Charts
                                     ↕                    ↑
                              SnapshotDiskCache       UI filters
```

`TokenStatsCore` resolves the CLI, runs reports, decodes JSON, coalesces refreshes, caches the last successful payload, and projects records into display data. `TokenStats` owns window and menu bar lifecycle, preferences, and UI state. Range, agent, search, and granularity changes project the cached payload in memory. The dashboard retains the last successful snapshot if a later refresh fails.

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

The standard suite uses local fixtures and subprocess stubs. To exercise the development engine against your local usage history, run `TOKENSTATS_REAL_SMOKE=1 swift test --filter RealCCUsageSmokeTests`.

## Privacy / 隐私

Usage logs and reports stay on your Mac. TokenStats has no telemetry or account requirement. Normal refreshes use `--offline` by default. Automatic and manual pricing refreshes contact GitHub (LiteLLM) and models.dev for public catalogs without sending usage logs or model names. Turning off offline mode allows ccusage to fetch prices.

用量日志和报告保留在本机，无需账号，也不收集遥测数据。常规刷新默认使用 `--offline`。自动或手动刷新价格表时，应用会从 GitHub（LiteLLM）和 models.dev 下载公开数据，不会上传用量日志或模型名称。关闭离线模式后，ccusage 可联网获取价格。

| Local data / 本地数据 | Path / 路径 |
| --- | --- |
| Usage snapshot / 用量快照 | `~/Library/Caches/TokenStats/snapshot_cache_v1.json` |
| Pricing catalog / 价格表 | `~/Library/Application Support/TokenStats/pricing_catalog_v1.json` |
| Merged user config and missing prices / 用户配置与补充价格 | `~/Library/Caches/TokenStats/merged_ccusage_config.json` |

## Roadmap

Version 2 is planned to add a native Swift engine for reading agent JSONL logs and a bundled pricing snapshot behind the existing provider interface.

## License

TokenStats is released under the [MIT License](LICENSE) © 2026 [ZhuJHua](https://github.com/ZhuJHua/TokenStats).

## Acknowledgements / 致谢

TokenStats includes [ccusage](https://github.com/ryoppippi/ccusage) v20.1.3 by ryoppippi (Copyright © 2025 ryoppippi, MIT License) for local usage parsing and pricing. The license ships at `Contents/Resources/THIRD_PARTY_LICENSES/ccusage-LICENSE`. Additional pricing comes from [LiteLLM](https://github.com/BerriAI/litellm) and [models.dev](https://models.dev).

感谢 ryoppippi 开发并以 MIT 许可证发布的 ccusage。应用随附其许可证原文。感谢 LiteLLM 和 models.dev 提供补充价格数据。
