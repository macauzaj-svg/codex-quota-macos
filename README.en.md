# Codex Quota for macOS

[中文](README.md)

An unofficial native macOS widget for the currently signed-in Codex account. View quota windows, reset countdowns and available official reset credits from a desktop window or the menu bar.

![UI illustration with demo data](docs/preview.svg)

## Features

- Quota and reset-credit polling every 30 seconds.
- Fresh account checks approximately every 5 seconds, with local login metadata checked every second.
- Clears old account data on account changes; reset confirmations are scoped to the user and workspace.
- Top, left and right edge docking, hover expansion and automatic collapse.
- Moving into the desktop creates a standalone window without an edge handle.
- Persistent placement and pinning, system light/dark appearance and reduced motion.
- Hover previews do not activate the app; deliberate clicks and interactions can focus it.

## Requirements and installation

macOS 13+, a signed-in Codex CLI with the app-server account methods, and a ChatGPT-backed Codex account. Download the matching arm64 or x86_64 ZIP from Releases, unzip it, and open `Codex 额度.app`.

Builds are ad-hoc signed and not Apple-notarized. Verify the source before following any macOS open prompt, or build locally. If no Release exists, build from source.

```sh
xcode-select --install  # only if Command Line Tools are missing
zsh build.command
"Codex 额度.app/Contents/MacOS/CodexQuota" --self-test
open "Codex 额度.app"
```

The bundled theme snapshot works without Astryx or Node.js. The native app is written to the project root; release ZIPs and SHA-256 files go to `dist/`. A source-only archive is written to the parent directory.

```sh
CODEX_QUOTA_ARCH=x86_64 zsh build.command
"Codex 额度.app/Contents/MacOS/CodexQuota" --check
```

Cross-compiling creates an architecture-specific release package without replacing the native app. Only the Apple Silicon build has been tested on the current local machine; test Intel builds on Intel hardware.

## Accounts, resets and privacy

Account data comes from the Codex login under the same `CODEX_HOME`. `CODEX_WIDGET_CLI` can select another CLI executable. The app uses `account/read`, `account/rateLimits/read`, and the official reset-credit consume method. Compatibility was checked with CLI `0.169.0-alpha.11.1`; these interfaces may change.

Exhausted quota does not mean signed out. With a verified current user and workspace and available reset credits, the reset button remains usable at 0%. Missing account metadata is cross-checked using the active `accountSession/list` session and the quota workspace. Transient quota errors retain previously verified data only while the identity and login source remain unchanged; reset eligibility expires when data becomes stale.

Remaining percentages are not exact token counts or API cash balances. Reset counts come from the backend, not an assumed monthly allowance. Confirming a reset may spend one real reset credit.

Authentication is handled by Codex. The app does not copy or store login tokens. Account identity is held in memory; preferences and pending reset identifiers are local. The app adds no independent telemetry, while Codex retains its own configuration.

## Contributing and releases

See [CONTRIBUTING.md](CONTRIBUTING.md), [SECURITY.md](SECURITY.md), and the [upload/release guide](docs/UPLOAD_GITHUB.md).

CI builds both architectures and runs offline self-tests on a matching runner. Pushing a `v` tag matching `VERSION` creates a draft Release; publishing it is a separate maintainer step. The workflows have not run remotely until the repository is uploaded.

Project code is MIT licensed. Astryx-derived theme values retain their original attribution; see [NOTICE.md](NOTICE.md) and [Astryx-LICENSE.txt](Astryx-LICENSE.txt).
