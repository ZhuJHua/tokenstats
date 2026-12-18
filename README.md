<picture>
  <source media="(prefers-color-scheme: dark)" srcset="./assets/banner-dark.svg">
  <source media="(prefers-color-scheme: light)" srcset="./assets/banner-light.svg">
  <img alt="TokenStats" src="./assets/banner-light.svg">
</picture>

<p align="center"><a href="README.zh-CN.md">简体中文</a> | English</p>

<p align="center"><a href="https://github.com/ZhuJHua/tokenstats/releases">Releases</a> | <a href="https://github.com/ZhuJHua/tokenstats/issues">Issues</a></p>

<p align="center">
  <img alt="GitHub Downloads" src="https://img.shields.io/github/downloads/ZhuJHua/tokenstats/total?style=for-the-badge&color=ff7070">
  <img alt="GitHub Stars" src="https://img.shields.io/github/stars/ZhuJHua/tokenstats?style=for-the-badge&color=965f8a">
  <img alt="GitHub Release" src="https://img.shields.io/github/v/release/ZhuJHua/tokenstats?style=for-the-badge&color=4f5e7f">
  <img alt="MIT License" src="https://img.shields.io/github/license/ZhuJHua/tokenstats?style=for-the-badge&color=4ac6b7">
</p>

## ✨ Features

- **Native macOS design**: built with SwiftUI in Light & Dark modes, featuring adaptive macOS 26 Liquid Glass styling and support for macOS 14+.
- **Single-day & trend analytics**: view Today or Yesterday with 7-day context, daily budget progress, and token/agent breakdowns, or explore 7D, 30D, Month, All, and custom ranges with a dual-axis token & cost chart.
- **Interactive drill-down**: click any chart bar, date, model, agent, or session to inspect input/output/cache breakdowns and jump straight to related sessions.
- **Token-first model rankings**: rank models by token volume or cost with one click across Overview, Models, and the menu bar popover.
- **Customizable menu bar**: choose from 7 live-preview menu bar styles (cost, tokens, cache hit rate, or combinations) with an instant 7-day popover.
- **Ready out of the box**: bundles `ccusage` natively for Apple Silicon with one-click pricing & model updates — no Node.js or external CLI required.
- **Local, lightweight & bilingual**: all logs stay on your Mac with zero telemetry, low memory usage, and full English & Simplified Chinese support.

## 📦 Download

<table>
  <tr><th>Platform</th><th>Requirement</th><th>Download</th></tr>
  <tr>
    <td>macOS (Apple Silicon)</td>
    <td>macOS 14 Sonoma or later</td>
    <td><a href="https://github.com/ZhuJHua/tokenstats/releases/latest">GitHub Releases</a></td>
  </tr>
</table>

Download the latest `.dmg` from [Releases](https://github.com/ZhuJHua/tokenstats/releases), open it, and drag **TokenStats.app** into **Applications**. Official releases are signed and notarized by Apple.

### Build from Source

```sh
git clone https://github.com/ZhuJHua/tokenstats.git
cd tokenstats
./scripts/bundle_app.sh
open build/TokenStats.app
```

## 🤝 Contributors

<a href="https://github.com/ZhuJHua/tokenstats/graphs/contributors">
  <img alt="Contributors" src="https://contrib.rocks/image?repo=ZhuJHua/tokenstats">
</a>

## 📄 License

[MIT License](LICENSE) © 2026 [ZhuJHua](https://github.com/ZhuJHua). Powered by [ccusage](https://github.com/ryoppippi/ccusage) (MIT).
