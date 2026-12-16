<picture>
  <source media="(prefers-color-scheme: dark)" srcset="https://socialify.git.ci/ZhuJHua/TokenStats/image?custom_description=A+native+macOS+dashboard+and+menu+bar+monitor+for+local+AI+coding+usage.&description=1&font=Jost&name=1&pattern=Plus&theme=Dark">
  <source media="(prefers-color-scheme: light)" srcset="https://socialify.git.ci/ZhuJHua/TokenStats/image?custom_description=A+native+macOS+dashboard+and+menu+bar+monitor+for+local+AI+coding+usage.&description=1&font=Jost&name=1&pattern=Plus&theme=Light">
  <img alt="TokenStats" src="https://socialify.git.ci/ZhuJHua/TokenStats/image?custom_description=A+native+macOS+dashboard+and+menu+bar+monitor+for+local+AI+coding+usage.&description=1&font=Jost&name=1&pattern=Plus&theme=Light">
</picture>

<p align="center">简体中文 | <a href="README.md">English</a></p>

<p align="center"><a href="https://github.com/ZhuJHua/TokenStats/releases">发行版下载</a>丨<a href="https://github.com/ZhuJHua/TokenStats/issues">问题反馈</a>丨<a href="CONTRIBUTING.md">参与贡献</a>丨<a href="SECURITY.md">安全策略</a></p>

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
  <img alt="内置 ccusage v20.1.3" src="https://img.shields.io/badge/ccusage-v20.1.3-12724e?style=for-the-badge">
</p>

## ✨ 功能

- **原生 macOS 设计**：基于 SwiftUI 打造，提供瓷白浅色与曜黑深色主题、克制的钴蓝强调色，以及自适应 Variant B macOS 26 Liquid Glass 图标与玻璃质感控件（在 macOS 14–15 上优雅降级为系统材质）。
- **双轴用量组合图**：在同一图表中直观绘制 Token 柱状图与平滑费用趋势曲线，配备日均参考虚线与悬浮详情胶囊，支持按日 / 周 / 月粒度切换，并可按多编程工具堆叠展示。
- **四栏概览指标条**：集中呈现总费用、总 Token（含缓存命中率与预估节省）、日均费用（含活跃天数与峰值）及日均 Token；开启「隐藏费用」后自动切换为三栏 Token 视图。
- **Token 优先的模型排行**：默认按 Token 总量排序，可在「概览」或「模型」页面一键切换为按费用排序，并同步联动模型排行、菜单栏弹窗与分组柱状图。
- **7 种菜单栏样式与弹窗**：在「设置 → 系统 → 菜单栏显示内容」中实时预览并选择仅图标、今日费用、今日 Token、缓存命中率或任意两项组合；弹窗内置独立的「今日 / 近 7 天 / 近 30 天」切换与 7 日趋势微图。
- **会话、项目与检查器**：提供可搜索、可排序的会话与项目账本，点击任意条目即可在右侧检查器查看输入 / 输出 / 缓存构成、按模型拆解、定价来源与服务层级明细。
- **内置 `ccusage` 引擎**：`TokenStats.app`（`cn.yooss.tokenstats`）直接内置原生 `arm64` 版 `ccusage v20.1.3`，无需安装 Node.js、Bun 或外部命令行工具。
- **一键同步价格表与模型**：在「设置 → 费用与预算 → 刷新价格表与模型」中按需拉取 [LiteLLM](https://github.com/BerriAI/litellm) 与 [models.dev](https://models.dev) 公开价格表，仅补充未定价模型，并始终优先保留用户的 `ccusage.json` 自定义覆盖。
- **轻快省内存与双语本地化**：常驻内存约 69 MB，结合 SHA-256 变更跳过机制、轻量元数据索引与后台线程快照投影，完整支持简体中文（`zh-Hans`）与英文（`en`）。

## 📦 安装

<table>
  <tr><th>平台</th><th>系统要求</th><th>获取方式</th></tr>
  <tr>
    <td>macOS（Apple Silicon <code>arm64</code>）</td>
    <td>macOS 14 Sonoma 或更高版本</td>
    <td><a href="https://github.com/ZhuJHua/TokenStats/releases/latest">GitHub Releases</a>（<code>.dmg</code> + <code>.sha256</code>）</td>
  </tr>
  <tr>
    <td>从源码构建</td>
    <td>Xcode 16+ &middot; Swift 6</td>
    <td><code>./scripts/bundle_app.sh</code></td>
  </tr>
</table>

### 下载 DMG 安装包

1. 前往 [GitHub Releases](https://github.com/ZhuJHua/TokenStats/releases) 下载最新的 `TokenStats-<version>-arm64.dmg`（及可选的 `.sha256` 校验文件）。
2. *（可选）* 校验安装包完整性：
   ```sh
   shasum -a 256 -c TokenStats-1.0.0-arm64.dmg.sha256
   ```
3. 双击打开 `.dmg`，将 **`TokenStats.app`** 拖入 **`/Applications`**（应用程序）文件夹。
4. 从「应用程序」启动 **TokenStats**。

> [!NOTE]
> **登录时启动提示：** 请先将 `TokenStats.app` 拖入 `/Applications` 后，再在「设置」中开启「登录时启动」。直接从挂载的 `.dmg` 镜像或下载目录注册 `SMAppService.mainApp` 会受到 macOS 路径限制。

> [!TIP]
> **未签名 / 开发版构建说明：** 经 Apple Developer ID 签名并公证的正式版本可直接打开，不会触发 Gatekeeper 拦截。若您运行的是 ad-hoc 开发版或本地自构建版本并遇到首次打开拦截，可在「系统设置 → 隐私与安全性」中点击「仍要打开」，或执行：
> ```sh
> xattr -dr com.apple.quarantine /Applications/TokenStats.app
> ```

### 从源码构建

```sh
git clone https://github.com/ZhuJHua/TokenStats.git
cd TokenStats
swift test
./scripts/bundle_app.sh
open build/TokenStats.app
```

首次运行 `scripts/bundle_app.sh` 时，会自动调用 `scripts/fetch_ccusage.sh` 下载固定版本的 `ccusage`（`darwin-arm64`）并分别校验压缩包与可执行文件的 SHA-256（之后离线复用 `build/vendor/` 缓存）；若本机已安装 Xcode，还会通过 `actool` 编译 `Resources/AppIcon.icon`，清理非系统本机 `LC_RPATH` 条目，按自底向上顺序对 `ccusage` 与 `TokenStats.app` 签名并执行 `codesign --verify --deep --strict` 校验。

修改 `Resources/AppIcon.icon` 后如需同步更新仓库内的 `Resources/AppIcon.icns` 回退图标，可执行 `./scripts/bundle_app.sh --regen-icon`。

## ⌨️ 快捷键

| 快捷键 | 功能 |
| --- | --- |
| `⌘R` | 立即刷新用量 |
| `⌘D` | 打开或聚焦主仪表盘窗口 |
| `⌘F` | 跳转到「会话与项目」并聚焦搜索框 |
| `⌘,` | 打开设置窗口 |
| `Esc` | 关闭右侧检查器、自定义日期弹窗或取消图表悬停 |
| `⌘Q` | 退出 TokenStats |

## 🔒 隐私与本地数据

所有用量日志与统计报告均保留在您的 Mac 本机。TokenStats 无需注册账号，不收集任何遥测数据。

- 常规刷新默认使用 `--offline` 离线模式。
- 手动或首次启动时的补充价格同步仅从 GitHub（`BerriAI/litellm`）与 `models.dev` 拉取公开价格表，绝不上传任何本地日志、提示词或模型使用记录。

| 本地数据 | 存储路径 |
| --- | --- |
| 用量快照缓存 | `~/Library/Caches/TokenStats/snapshot_cache_v1.json` |
| 合并后的 `ccusage` 配置（补充缺失模型价格） | `~/Library/Caches/TokenStats/merged_ccusage_config.json` |
| 已同步的价格表缓存 | `~/Library/Application Support/TokenStats/pricing_catalog_v1.json` |
| 价格表轻量元数据索引 | `~/Library/Application Support/TokenStats/pricing_catalog_meta_v1.json` |

## 🏗️ 架构概览

```text
本地 AI 工具日志 ──▶ 内置 ccusage (arm64) ──▶ CCUsageCLIProvider (SHA-256 变更校验)
                                                    │
                                                    ▼
SwiftUI + Charts 界面 ◀── AppStore (@Observable) ◀── DashboardProjector ◀── SnapshotDiskCache
```

项目采用清晰的双 Target Swift 6 架构：

- **`TokenStatsCore`**（`Foundation` + `CryptoKit`）：负责引擎解析（`CCUsageExecutableResolver`）、子进程调度（`CCUsageProcessRunner`）、JSON 解码、SHA-256 变更检测与并发刷新合并（`RefreshCoordinator`）、磁盘快照缓存（`SnapshotDiskCache`）、按需价格表同步与配置合并（`PricingCatalogStore`、`CCUsageConfigMerger`）、纯函数数据投影（`DashboardProjector`）、格式化及 `en` / `zh-Hans` 双语本地化（`L10n`）。
- **`TokenStats`**（`SwiftUI` + `AppKit` + `Charts` + `ServiceManagement`）：负责窗口与 `MenuBarExtra` 生命周期（`TokenStatsApp`、`AppDelegate`）、可观测状态管理（`AppStore`）、设计 Token 与 Liquid Glass 封装（`DesignTokens`、`TDGlass`），以及全部页面与图表 / 账本组件。

## 🚀 签名、公证与发布

`scripts/release_dmg.sh` 负责构建 `TokenStats.app`、准备含 `/Applications` 软链接的暂存目录、调用系统原生 `hdiutil` 生成压缩 UDZO `.dmg`、按配置执行签名与公证，并生成 `.sha256` 校验文件。

### 本地 Ad-Hoc 测试打包

```sh
./scripts/release_dmg.sh --skip-notarize
# 生成 dist/TokenStats-1.0.0-arm64.dmg 与 dist/TokenStats-1.0.0-arm64.dmg.sha256
```

### Developer ID 签名与公证发布

1. 在登录钥匙串中安装 **Developer ID Application** 证书（可通过 `security find-identity -v -p codesigning` 确认）。
2. 一次性配置 `notarytool` 钥匙串凭据：
   ```sh
   xcrun notarytool store-credentials "TokenStats-Notary" \
     --apple-id "you@example.com" \
     --team-id "YOUR_TEAM_ID" \
     --password "xxxx-xxxx-xxxx-xxxx"
   ```
3. 一键打包、签名、公证、装订票据并执行 Gatekeeper 校验：
   ```sh
   ./scripts/release_dmg.sh \
     --version 1.0.0 \
     --identity "Developer ID Application: Your Name (YOUR_TEAM_ID)" \
     --notary-profile "TokenStats-Notary"
   ```

推送版本标签（例如 `git tag v1.0.0 && git push origin v1.0.0`）会自动触发 [`.github/workflows/release.yml`](.github/workflows/release.yml) 在 `macos-15`（`arm64`）上构建并发布 GitHub Release；在仓库 Secrets 中配置 Developer ID 与公证凭据后，CI 将自动完成签名与公证。

### 开发与测试

```sh
swift test
swift build -c release
```

默认测试集完全离线运行，使用本地固定样本与子进程桩。如需结合本机真实用量历史执行冒烟测试：

```sh
TOKENSTATS_REAL_SMOKE=1 swift test --filter RealCCUsageSmokeTests
```

## 🤝 贡献者

<a href="https://github.com/ZhuJHua/TokenStats/graphs/contributors">
  <img alt="Contributors" src="https://contrib.rocks/image?repo=ZhuJHua/TokenStats">
</a>

欢迎提交 Issue 与 Pull Request，详情请参考 [CONTRIBUTING.md](CONTRIBUTING.md) 与 [SECURITY.md](SECURITY.md)。

## 📄 许可证与致谢

- **TokenStats** 基于 [MIT License](LICENSE) 开源 — Copyright © 2026 [ZhuJHua](https://github.com/ZhuJHua)。
- 内置引擎 **ccusage**（`v20.1.3`）由 [ryoppippi](https://github.com/ryoppippi/ccusage) 开发（Copyright © 2025 ryoppippi，MIT 许可证），许可证原文随附于 `TokenStats.app/Contents/Resources/THIRD_PARTY_LICENSES/ccusage-LICENSE`。
- 补充模型价格数据按需来自 [LiteLLM](https://github.com/BerriAI/litellm) 与 [models.dev](https://models.dev)。
