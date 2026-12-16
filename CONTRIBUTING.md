# Contributing to TokenStats

Thank you for your interest in contributing to **TokenStats**!

## Development Requirements

- Apple Silicon (`arm64`) Mac running **macOS 14 Sonoma** or later
- **Xcode 16+** with **Swift 6**

## Getting Started

1. Fork and clone the repository:
   ```sh
   git clone https://github.com/ZhuJHua/TokenStats.git
   cd TokenStats
   ```
2. Run the unit test suite (runs offline using local fixtures):
   ```sh
   swift test
   ```
3. Build a release binary and verify there are no warnings:
   ```sh
   swift build -c release
   ```
4. Assemble and launch the packaged `.app` bundle:
   ```sh
   ./scripts/bundle_app.sh
   open build/TokenStats.app
   ```

To run the opt-in smoke test against your local AI usage logs:
```sh
TOKENSTATS_REAL_SMOKE=1 swift test --filter RealCCUsageSmokeTests
```

## Architecture & Coding Guidelines

- **Module boundaries**: Keep `TokenStatsCore` strictly platform-independent (`Foundation` / `CryptoKit` only — no SwiftUI or AppKit imports). Place macOS views, state, and Liquid Glass / AppKit integration in `TokenStats`.
- **Swift 6 concurrency**: Maintain strict concurrency cleanliness (`swiftLanguageModes: [.v6]`) with zero compiler warnings.
- **Localization**: Any new user-facing copy must be added to both `Sources/TokenStatsCore/Resources/en.lproj/Localizable.strings` and `Sources/TokenStatsCore/Resources/zh-Hans.lproj/Localizable.strings`, validated with `plutil -lint`.
- **Privacy & binary hygiene**: Never commit personal usage logs, local machine paths, or vendored CLI binaries (`build/` and `dist/` are gitignored).
- **Tests**: Add or update unit tests in `Tests/TokenStatsTests/` for any change to parsing, projection, caching, pricing, or formatting logic.

## Pull Request Checklist

Before opening a pull request, please verify:

- [ ] `swift test` passes completely
- [ ] `swift build -c release` compiles with 0 warnings
- [ ] `./scripts/bundle_app.sh` produces a valid signed `TokenStats.app`
- [ ] Both `en` and `zh-Hans` strings are updated if UI text changed
- [ ] PR description clearly explains the motivation and testing performed

## License

By contributing to TokenStats, you agree that your contributions will be licensed under the [MIT License](LICENSE).
