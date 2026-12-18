<picture>
  <source media="(prefers-color-scheme: dark)" srcset="./assets/banner-dark.svg">
  <source media="(prefers-color-scheme: light)" srcset="./assets/banner-light.svg">
  <img alt="TokenStats" src="./assets/banner-light.svg">
</picture>

<p align="center">简体中文 | <a href="README.md">English</a></p>

<p align="center"><a href="https://github.com/ZhuJHua/tokenstats/releases">发行版下载</a>丨<a href="https://github.com/ZhuJHua/tokenstats/issues">问题反馈</a></p>

<p align="center">
  <img alt="GitHub Downloads" src="https://img.shields.io/github/downloads/ZhuJHua/tokenstats/total?style=for-the-badge&color=ff7070">
  <img alt="GitHub Stars" src="https://img.shields.io/github/stars/ZhuJHua/tokenstats?style=for-the-badge&color=965f8a">
  <img alt="GitHub Release" src="https://img.shields.io/github/v/release/ZhuJHua/tokenstats?style=for-the-badge&color=4f5e7f">
  <img alt="MIT License" src="https://img.shields.io/github/license/ZhuJHua/tokenstats?style=for-the-badge&color=4ac6b7">
</p>

## ✨ 功能

- **原生 macOS 体验**：纯 SwiftUI 打造，支持浅色 / 深色主题与 macOS 26 液态玻璃效果，兼容 macOS 14 及以上版本。
- **单日与趋势统计**：查看「今日 / 昨日」时自动展示 7 日上下文、每日预算进度与 Token / 工具构成；支持近 7 天、30 天、本月、全部及自定义区间的双轴 Token 与费用组合图。
- **全图可点击下钻**：点击任意柱体、日期、模型、工具或会话，即可在右侧面板查看输入 / 输出 / 缓存明细并一键跳转相关会话。
- **模型用量排行**：默认按 Token 总量排序，支持一键切换按费用排序，主界面与菜单栏弹窗实时同步。
- **自定义菜单栏**：内置 7 种菜单栏显示样式（费用、Token、缓存命中率或组合显示），并配备快捷 7 日趋势弹窗。
- **开箱即用**：内置 Apple Silicon 原生 `ccusage` 引擎，支持应用内一键更新模型价格表，无需安装 Node.js 或外部 CLI。
- **纯本地、轻量、双语**：所有用量日志仅保留在本地，无遥测上传，内存占用低，完整支持简体中文与英文。

## 📦 下载

<table>
  <tr><th>平台</th><th>系统要求</th><th>获取方式</th></tr>
  <tr>
    <td>macOS（Apple Silicon）</td>
    <td>macOS 14 Sonoma 或更高版本</td>
    <td><a href="https://github.com/ZhuJHua/tokenstats/releases/latest">GitHub Releases</a></td>
  </tr>
</table>

前往 [Releases](https://github.com/ZhuJHua/tokenstats/releases) 下载最新 `.dmg` 安装包，打开后将 **TokenStats.app** 拖入「应用程序」即可使用。正式版本均经过 Apple 签名与公证。

### 从源码构建

```sh
git clone https://github.com/ZhuJHua/tokenstats.git
cd tokenstats
./scripts/bundle_app.sh
open build/TokenStats.app
```

## 🤝 贡献者

<a href="https://github.com/ZhuJHua/tokenstats/graphs/contributors">
  <img alt="Contributors" src="https://contrib.rocks/image?repo=ZhuJHua/tokenstats">
</a>

## 📄 许可证

[MIT License](LICENSE) © 2026 [ZhuJHua](https://github.com/ZhuJHua)。统计引擎基于 [ccusage](https://github.com/ryoppippi/ccusage)（MIT）。
