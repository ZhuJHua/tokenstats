<picture>
  <source media="(prefers-color-scheme: dark)" srcset="https://socialify.git.ci/ZhuJHua/TokenStats/image?custom_description=A+native+macOS+dashboard+and+menu+bar+monitor+for+local+AI+coding+usage.&description=1&font=Jost&name=1&pattern=Plus&theme=Dark">
  <source media="(prefers-color-scheme: light)" srcset="https://socialify.git.ci/ZhuJHua/TokenStats/image?custom_description=A+native+macOS+dashboard+and+menu+bar+monitor+for+local+AI+coding+usage.&description=1&font=Jost&name=1&pattern=Plus&theme=Light">
  <img alt="TokenStats" src="https://socialify.git.ci/ZhuJHua/TokenStats/image?custom_description=A+native+macOS+dashboard+and+menu+bar+monitor+for+local+AI+coding+usage.&description=1&font=Jost&name=1&pattern=Plus&theme=Light">
</picture>

<p align="center"><a href="README.zh-CN.md">简体中文</a> | English</p>

<p align="center"><a href="https://github.com/ZhuJHua/TokenStats/releases">Releases</a> | <a href="https://github.com/ZhuJHua/TokenStats/issues">Issues</a> | <a href="CONTRIBUTING.md">Contributing</a> | <a href="SECURITY.md">Security</a></p>

<p align="center">
  <img alt="GitHub Downloads" src="https://img.shields.io/github/downloads/ZhuJHua/TokenStats/total?style=for-the-badge&color=ff7070">
  <img alt="GitHub Stars" src="https://img.shields.io/github/stars/ZhuJHua/TokenStats?style=for-the-badge&color=965f8a">
  <img alt="GitHub Release" src="https://img.shields.io/github/v/release/ZhuJHua/TokenStats?style=for-the-badge&color=4f5e7f">
  <img alt="MIT License" src="https://img.shields.io/github/license/ZhuJHua/TokenStats?style=for-the-badge&color=4ac6b7">
</p>

<p align="center">
  <img alt="macOS 14+" src="https://img.shields.io/badge/macOS-14%2B-111318?style=for-the-badge&logo=apple&logoColor=white">
  <img alt="Apple Silicon arm64" src="https://img.shields.io/badge/Apple%20Silicon-arm64-3451d1?style=for-the-badge">
  <img alt="Swift 6" src="https://img.shields.io/badge/Swift-6-f05138?style=for-the-badge&logo=swift&logoColor=white">
  <img alt="Built-in ccusage v20.1.3" src="https://img.shields.io/badge/ccusage-v20.1.3-12724e?style=for-the-badge">
</p>

## ✨ Features

- **Native macOS design**: built in SwiftUI with porcelain Light and obsidian Dark themes, cobalt accents, and an adaptive Variant B macOS 26 Liquid Glass icon and chrome (with graceful system material fallbacks on macOS 14–15).
- **Dual-axis usage chart**: plots token volume bars alongside a smooth cost trend curve, a daily average reference line, and an interactive hover readout across daily, weekly, or monthly buckets — plus optional multi-agent stacking.
- **4-column overview strip**: surfaces Total Cost, Total Tokens (with cache hit rate and estimated savings), Daily Average (with active days and peak), and Tokens per Day, adapting cleanly to a 3-column token view when Hide Cost is enabled.
- **Token-first model rankings**: ranks models by token volume by default and switches to cost with one click from **Overview** or **Models**, staying synchronized across rankings, the menu bar popover, and grouped charts.
- **7 customizable menu bar styles**: live-preview Icon Only, Today's Cost, Today's Tokens, Cache Hit Rate, or any two-metric combination in **Settings → System → Menu bar label**, paired with independent **Today / 7D / 30D** views and a 7-day mini chart in the popover.
- **Sessions, projects & inspector**: searchable, sortable ledgers with a trailing inspector showing input/output/cache breakdowns, per-model splits, pricing provenance, and service tiers.
- **Built-in `ccusage` engine**: bundles native `arm64` `ccusage v20.1.3` inside `TokenStats.app` (`cn.yooss.tokenstats`) — no Node.js, Bun, or separate CLI installation required.
- **One-click pricing & models sync**: fetches supplemental pricing from [LiteLLM](https://github.com/BerriAI/litellm) and [models.dev](https://models.dev) in **Settings → Cost and budget → Refresh pricing & models**, filling only unpriced models while preserving your `ccusage.json` overrides.
- **Lightweight & bilingual**: ~69 MB typical memory footprint with SHA-256 skip-on-unchanged refreshes, metadata-only pricing lookups, off-main-thread snapshot projection, and full English (`en`) and Simplified Chinese (`zh-Hans`) localization.

## 📦 Installation

<table>
  <tr><th>Platform</th><th>Requirement</th><th>Download</th></tr>
  <tr>
    <td>macOS (Apple Silicon <code>arm64</code>)</td>
    <td>macOS 14 Sonoma or later</td>
    <td><a href="https://github.com/ZhuJHua/TokenStats/releases/latest">GitHub Releases</a> (<code>.dmg</code> + <code>.sha256</code>)</td>
  </tr>
  <tr>
    <td>Build from source</td>
    <td>Xcode 16+ &middot; Swift 6</td>
    <td><code>./scripts/bundle_app.sh</code></td>
  </tr>
</table>

### Download DMG

1. Download the latest `TokenStats-<version>-arm64.dmg` (and optional `.sha256` checksum) from [GitHub Releases](https://github.com/ZhuJHua/TokenStats/releases).
2. *(Optional)* Verify the checksum:
   ```sh
   shasum -a 256 -c TokenStats-1.0.0-arm64.dmg.sha256
   ```
3. Open the `.dmg` and drag **`TokenStats.app`** into **`/Applications`**.
4. Launch **TokenStats** from `/Applications`.

> [!NOTE]
> **Launch at login:** Drag `TokenStats.app` into `/Applications` before enabling **Launch at login** in Settings. Registering `SMAppService.mainApp` from a mounted disk image or translocated Downloads folder is restricted by macOS.

> [!TIP]
> **Unsigned / development builds:** Official Developer ID–signed and notarized releases open without Gatekeeper warnings. If you run an ad-hoc development build (or build locally without a Developer ID certificate) and macOS blocks the first launch, allow it in **System Settings → Privacy & Security → Open Anyway**, or clear quarantine:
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

Pass `--regen-icon` to `./scripts/bundle_app.sh` after editing `Resources/AppIcon.icon` to refresh the checked-in `Resources/AppIcon.icns` fallback.

## ⌨️ Keyboard Shortcuts

| Shortcut | Action |
| --- | --- |
| `⌘R` | Refresh usage |
| `⌘D` | Open or focus the main dashboard window |
| `⌘F` | Switch to Sessions & Projects and focus search |
| `⌘,` | Open Settings |
| `Esc` | Dismiss inspector, custom date sheet, or active chart hover |
| `⌘Q` | Quit TokenStats |

## 🔒 Privacy & Local Data

All usage logs and reports stay on your Mac. TokenStats requires no account and collects zero telemetry.

- Regular refreshes run `ccusage` with `--offline` by default.
- On-demand or first-launch supplemental pricing syncs fetch only public pricing catalogs from GitHub (`BerriAI/litellm`) and `models.dev` — no local logs, prompts, or usage history are ever uploaded.

| Local Data | Path |
| --- | --- |
| Usage snapshot cache | `~/Library/Caches/TokenStats/snapshot_cache_v1.json` |
| Merged `ccusage` config (missing model prices) | `~/Library/Caches/TokenStats/merged_ccusage_config.json` |
| Synced pricing catalog | `~/Library/Application Support/TokenStats/pricing_catalog_v1.json` |
| Pricing catalog metadata sidecar | `~/Library/Application Support/TokenStats/pricing_catalog_meta_v1.json` |

## 🏗️ Architecture

```text
Local AI agent logs ──▶ Built-in ccusage (arm64) ──▶ CCUsageCLIProvider (SHA-256 digest)
                                                            │
                                                            ▼
SwiftUI + Charts UI ◀── AppStore (@Observable) ◀── DashboardProjector ◀── SnapshotDiskCache
```

TokenStats is organized into two Swift 6 targets:

- **`TokenStatsCore`** (`Foundation` + `CryptoKit`): CLI resolution (`CCUsageExecutableResolver`), subprocess execution (`CCUsageProcessRunner`), JSON decoding, SHA-256 change detection and refresh coalescing (`RefreshCoordinator`), disk snapshot caching (`SnapshotDiskCache`), on-demand pricing catalog and config merging (`PricingCatalogStore`, `CCUsageConfigMerger`), pure snapshot projection (`DashboardProjector`), formatting, and `en` / `zh-Hans` localization (`L10n`).
- **`TokenStats`** (`SwiftUI` + `AppKit` + `Charts` + `ServiceManagement`): window and `MenuBarExtra` lifecycle (`TokenStatsApp`, `AppDelegate`), observable UI state (`AppStore`), design tokens and Liquid Glass helpers (`DesignTokens`, `TDGlass`), views, and custom chart/ledger components.

## 🚀 Signing, Notarization & Release

`scripts/release_dmg.sh` builds `TokenStats.app`, stages it alongside an `/Applications` symlink, creates a compressed UDZO DMG with native `hdiutil`, signs and notarizes when configured, and writes a `.sha256` checksum file.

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

Pushing a version tag (`git tag v1.0.0 && git push origin v1.0.0`) triggers [`.github/workflows/release.yml`](.github/workflows/release.yml) on `macos-15` (`arm64`). When Developer ID and notarization secrets are configured in repository settings, CI automatically signs and notarizes the DMG before publishing it to GitHub Releases.

### Development & Testing

```sh
swift test
swift build -c release
```

The default test suite runs offline using local fixtures and subprocess stubs. To run the optional smoke test against your machine's real local usage history:

```sh
TOKENSTATS_REAL_SMOKE=1 swift test --filter RealCCUsageSmokeTests
```

## 🤝 Contributors

<a href="https://github.com/ZhuJHua/TokenStats/graphs/contributors">
  <img alt="Contributors" src="https://contrib.rocks/image?repo=ZhuJHua/TokenStats">
</a>

Contributions are welcome — see [CONTRIBUTING.md](CONTRIBUTING.md) and [SECURITY.md](SECURITY.md).

## 📄 License & Credits

- **TokenStats** is released under the [MIT License](LICENSE) — Copyright © 2026 [ZhuJHua](https://github.com/ZhuJHua).
- **ccusage** (`v20.1.3`) is developed by [ryoppippi](https://github.com/ryoppippi/ccusage) — Copyright © 2025 ryoppippi, MIT License. Its license text is bundled at `TokenStats.app/Contents/Resources/THIRD_PARTY_LICENSES/ccusage-LICENSE`.
- Supplemental model pricing metadata is sourced on demand from [LiteLLM](https://github.com/BerriAI/litellm) and [models.dev](https://models.dev).
