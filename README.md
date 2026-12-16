# TokenStats

English | [简体中文](README.zh-CN.md)

A native macOS dashboard and menu bar monitor for local AI coding usage — fast, private, and powered by a built-in native `arm64` `ccusage` engine.

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-111318) ![Apple Silicon](https://img.shields.io/badge/Apple%20Silicon-arm64-3451D1) ![Swift 6](https://img.shields.io/badge/Swift-6-F05138) ![MIT License](https://img.shields.io/badge/license-MIT-12724E)

## Highlights

- **Modern Minimalist macOS Design**: Built in native SwiftUI with Light (porcelain) and Dark (obsidian) themes, refined cobalt accents, and adaptive macOS 26 Liquid Glass icon and chrome (with graceful material fallbacks on macOS 14–15).
- **Unified Dual-Axis Usage Chart**: Plots token volume bars alongside a smooth cost trend curve, daily average reference line, and interactive hover readout across daily, weekly, or monthly buckets — plus optional multi-agent stacking.
- **At-a-Glance Overview**: A 4-column metric strip surfaces Total Cost, Total Tokens (with cache hit rate and estimated savings), Daily Average (with active days and peak), and Tokens per Day, adapting cleanly when Hide Cost is enabled.
- **Token-First Model Rankings**: Models rank by token volume by default and can switch to cost from **Overview** or **Models**, staying synchronized across rankings, the menu bar popover, and grouped agent charts.
- **7 Customizable Menu Bar Styles**: Live-preview and choose between Icon Only, Today's Cost, Today's Tokens, Cache Hit Rate, or any two-metric combination in **Settings → System → Menu bar label**. The popover provides independent **Today / 7D / 30D** views, a 7-day mini chart, and quick jumps to top models.
- **Sessions, Projects & Inspector**: Searchable, sortable ledgers with a trailing inspector showing input/output/cache breakdowns, per-model splits, pricing provenance, and service tiers.
- **Zero-Dependency Built-In Engine**: Ships with native `arm64` `ccusage v20.1.3` inside `TokenStats.app` — no Node.js, Bun, or separate CLI installation required.
- **One-Click Pricing & Models Sync**: Download supplemental pricing from [LiteLLM](https://github.com/BerriAI/litellm) and [models.dev](https://models.dev) in **Settings → Cost and budget → Refresh pricing & models**. TokenStats fills in only models reported as unpriced while preserving your own `ccusage.json` overrides.
- **Lightweight & Efficient**: ~69 MB typical memory footprint with SHA-256 skip-on-unchanged refreshes, metadata-only pricing lookups, and off-main-thread snapshot projection.
- **Full Localization**: Complete English (`en`) and Simplified Chinese (`zh-Hans`) support, following macOS system language or selectable in Settings.

## Requirements

- **Runtime**: Apple Silicon (`arm64`) Mac running **macOS 14 Sonoma** or later.
- **Building from source**: Xcode 16 or later with **Swift 6**.

## Installation

### Download from GitHub Releases

1. Download the latest `TokenStats-<version>-arm64.dmg` (and optional `.sha256` checksum) from [GitHub Releases](https://github.com/ZhuJHua/TokenStats/releases).
2. *(Optional)* Verify the checksum:
   ```sh
   shasum -a 256 -c TokenStats-1.0.0-arm64.dmg.sha256
   ```
3. Open the `.dmg` and drag **`TokenStats.app`** into **`/Applications`**.
4. Launch **TokenStats** from `/Applications`.

> **Launch at Login note:** Drag `TokenStats.app` into `/Applications` before enabling **Launch at login** in Settings. Registering `SMAppService.mainApp` from a mounted disk image or translocated Downloads folder is restricted by macOS.

> **Unsigned / development builds:** Official Developer ID–signed and notarized releases open without Gatekeeper warnings. If you download an ad-hoc development build (or build locally without a Developer ID certificate) and macOS blocks the first launch, either allow it in **System Settings → Privacy & Security → Open Anyway**, or run:
> ```sh
> xattr -dr com.apple.quarantine /Applications/TokenStats.app
> ```

### Build from Source

```sh
git clone https://github.com/ZhuJHua/TokenStats.git
cd TokenStats
swift test
./scripts/bundle_app.sh
open build/TokenStats.app
```

On the first run, `scripts/bundle_app.sh` downloads the pinned `ccusage` `darwin-arm64` binary via `scripts/fetch_ccusage.sh`, verifies SHA-256 checksums for both the archive and executable (reusing `build/vendor/` offline afterward), compiles `Resources/AppIcon.icon` via `actool` when Xcode is available, strips non-system `LC_RPATH` entries, signs `ccusage` and `TokenStats.app` bottom-up, and verifies the bundle with `codesign --verify --deep --strict`.

Pass `--regen-icon` to `./scripts/bundle_app.sh` when updating `Resources/AppIcon.icon` to refresh the checked-in `Resources/AppIcon.icns` fallback.

## Keyboard Shortcuts

| Shortcut | Action |
| --- | --- |
| `⌘R` | Refresh usage |
| `⌘D` | Open or focus the main dashboard window |
| `⌘F` | Switch to Sessions & Projects and focus search |
| `⌘,` | Open Settings |
| `Esc` | Dismiss inspector, custom date sheet, or active chart hover |
| `⌘Q` | Quit TokenStats |

## Architecture Overview

```text
Local AI agent logs ──▶ Built-in ccusage (arm64) ──▶ CCUsageCLIProvider (SHA-256 digest)
                                                            │
                                                            ▼
SwiftUI + Charts UI ◀── AppStore (@Observable) ◀── DashboardProjector ◀── SnapshotDiskCache
```

TokenStats is structured into two Swift 6 targets:

- **`TokenStatsCore`** (`Foundation` + `CryptoKit`): CLI resolution (`CCUsageExecutableResolver`), subprocess execution (`CCUsageProcessRunner`), JSON decoding, SHA-256 change detection & refresh coalescing (`RefreshCoordinator`), disk snapshot caching (`SnapshotDiskCache`), on-demand pricing catalog & config merging (`PricingCatalogStore`, `CCUsageConfigMerger`), pure snapshot projection (`DashboardProjector`), formatting, and `en` / `zh-Hans` localization (`L10n`).
- **`TokenStats`** (`SwiftUI` + `AppKit` + `Charts` + `ServiceManagement`): Window & `MenuBarExtra` lifecycle (`TokenStatsApp`, `AppDelegate`), observable UI state (`AppStore`), design system & Liquid Glass helpers (`DesignTokens`, `TDGlass`), views, and custom chart/ledger components.

For deeper details, see [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) and [docs/DESIGN_SPEC.md](docs/DESIGN_SPEC.md).

## Privacy & Local Data

All usage logs and reports stay on your Mac. TokenStats requires no account and collects zero telemetry.

- Regular refreshes run `ccusage` with `--offline` by default.
- Manual or first-launch supplemental pricing refreshes fetch only public catalogs from GitHub (`BerriAI/litellm`) and `models.dev` — no local logs, prompts, or model usage data are ever sent.

| Local Data | Path |
| --- | --- |
| Usage snapshot cache | `~/Library/Caches/TokenStats/snapshot_cache_v1.json` |
| Merged `ccusage` config (missing model prices) | `~/Library/Caches/TokenStats/merged_ccusage_config.json` |
| Synced pricing catalog | `~/Library/Application Support/TokenStats/pricing_catalog_v1.json` |
| Pricing catalog metadata sidecar | `~/Library/Application Support/TokenStats/pricing_catalog_meta_v1.json` |

## Signing, Notarization & Release Guide

`scripts/release_dmg.sh` builds `TokenStats.app`, stages it alongside an `/Applications` symlink, creates a compressed UDZO DMG using native `hdiutil`, signs and notarizes when configured, and writes a `.sha256` checksum file.

### Local Ad-Hoc DMG (Testing)

```sh
./scripts/release_dmg.sh --skip-notarize
# Produces dist/TokenStats-1.0.0-arm64.dmg and dist/TokenStats-1.0.0-arm64.dmg.sha256
```

### Signed & Notarized Release DMG (Developer ID)

1. Install a **Developer ID Application** certificate in your login Keychain (`security find-identity -v -p codesigning`).
2. Store an App Store Connect API or Apple ID notary profile once:
   ```sh
   xcrun notarytool store-credentials "TokenStats-Notary" \
     --apple-id "you@example.com" \
     --team-id "YOUR_TEAM_ID" \
     --password "xxxx-xxxx-xxxx-xxxx"
   ```
3. Build, sign, notarize, staple, and Gatekeeper-verify the DMG:
   ```sh
   ./scripts/release_dmg.sh \
     --version 1.0.0 \
     --identity "Developer ID Application: Your Name (YOUR_TEAM_ID)" \
     --notary-profile "TokenStats-Notary"
   ```

Tagging a release (`git tag v1.0.0 && git push origin v1.0.0`) also triggers [`.github/workflows/release.yml`](.github/workflows/release.yml) on `macos-15` (`arm64`). When Developer ID and notarization secrets are configured in repository settings, CI automatically signs and notarizes the DMG before publishing it to GitHub Releases.

## Development & Testing

```sh
swift test
swift build -c release
```

The standard test suite runs offline using local fixtures and subprocess stubs. To run the optional smoke test against your machine's real local usage history:

```sh
TOKENSTATS_REAL_SMOKE=1 swift test --filter RealCCUsageSmokeTests
```

Contributions are welcome — see [CONTRIBUTING.md](CONTRIBUTING.md) and [SECURITY.md](SECURITY.md).

## License & Attribution

- **TokenStats** is released under the [MIT License](LICENSE) — Copyright © 2026 [ZhuJHua](https://github.com/ZhuJHua/TokenStats).
- **ccusage** (`v20.1.3`) is developed by [ryoppippi](https://github.com/ryoppippi/ccusage) — Copyright © 2025 ryoppippi, MIT License. Its license is bundled at `TokenStats.app/Contents/Resources/THIRD_PARTY_LICENSES/ccusage-LICENSE`.
- Supplemental model pricing metadata is sourced on demand from [LiteLLM](https://github.com/BerriAI/litellm) and [models.dev](https://models.dev).
