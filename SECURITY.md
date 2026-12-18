# Security Policy

## Supported Versions

Security updates are provided for the latest released version of **TokenStats** (`v1.x`) on macOS 14+ (`arm64`).

## Threat Model & Privacy Guarantees

- TokenStats reads local AI coding usage logs through its bundled `ccusage` binary and never uploads usage logs, prompts, or model usage records.
- Regular refreshes run `ccusage` in `--offline` mode by default.
- Optional pricing updates fetch only public JSON catalogs over HTTPS from GitHub (`BerriAI/litellm`) and `models.dev`.
- Release packaging (`scripts/fetch_ccusage.sh`) pins exact SHA-256 checksums for both the upstream `@ccusage/ccusage-darwin-arm64` archive and binary.

## Reporting a Vulnerability

Please **do not** open a public GitHub issue for security vulnerabilities.

Instead, report vulnerabilities privately through [GitHub Security Advisories](https://github.com/ZhuJHua/tokenstats/security/advisories/new) with:

- A clear description of the issue and potential impact
- Steps to reproduce or a minimal proof of concept
- Affected macOS version and TokenStats version

We will acknowledge reports within **5 business days** and coordinate a fix and disclosure timeline with you.
