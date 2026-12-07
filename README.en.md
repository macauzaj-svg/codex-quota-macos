# Pipit for macOS

[中文](README.md)

An unofficial native macOS widget for the currently signed-in Codex account. View quota windows, reset countdowns and available official reset credits from a desktop window or the menu bar.

![UI illustration with demo data](docs/preview.svg)

Pipit is a small, quiet menu-bar companion, currently focused on Codex account quota.

## Features

- Instant English / Simplified Chinese / Follow system switching, saved across launches.
- A1 Pearl icon: cool pearl white, midnight-blue terminal and two quota-cycle arcs, generated reproducibly with AppKit.
- Opt-in low-quota notifications at ≤20% and ≤10%, deduplicated per user/workspace and quota window across restarts.
- Silent background synchronization keeps verified data and actions stable; progress appears for explicit refresh and reset.
- Quota and reset-credit polling every 30 seconds.
- Fresh account checks approximately every 5 seconds, with local login metadata checked every second.
- Clears old account data on account changes; reset confirmations are scoped to the user and workspace.
- Top, left and right edge docking, hover expansion and automatic collapse.
- Moving into the desktop creates a standalone window without an edge handle.
- Persistent placement and pinning, system light/dark appearance and reduced motion.
- Hover previews do not activate the app; deliberate clicks and interactions can focus it.

## Requirements and installation

macOS 13+, a signed-in Codex CLI with the app-server account methods, and a ChatGPT-backed Codex account. Download the matching arm64 or x86_64 ZIP from Releases, unzip it, and open `Pipit.app`.

Builds are ad-hoc signed and not Apple-notarized. Verify the source before following any macOS open prompt, or build locally. If no Release exists, build from source.

```sh
xcode-select --install  # only if Command Line Tools are missing
zsh build.command
"Pipit.app/Contents/MacOS/CodexQuota" --self-test
python3 scripts/test_connection.py
open "Pipit.app"
```

The bundled theme snapshot works without Astryx or Node.js. The native app is written to the project root; release ZIPs and SHA-256 files go to `dist/`. A source-only archive is written to the parent directory.

```sh
CODEX_QUOTA_ARCH=x86_64 zsh build.command
"Pipit.app/Contents/MacOS/CodexQuota" --check
```

Cross-compiling creates an architecture-specific release package without replacing the native app. Only the Apple Silicon build has been tested on the current local machine; test Intel builds on Intel hardware.

## Language

Open **PP → Language**, or click or right-click the app icon in the widget and choose **Language**. Select **Follow system / 简体中文 / English**. Changes apply instantly to the window, menus, confirmation dialogs, countdowns and future notifications. Your choice survives restart. Unsupported system languages fall back to English.

Account names, workspace names and raw backend errors remain as received. Switching language does not change quota, reset credits, alert deduplication or placement.

## Low-quota notifications

Use **PP → Low-quota alerts → Enable alerts (20% / 10%)** to enable and allow macOS notifications. Notifications are off by default; launch never prompts for permission. The submenu also offers a test notification and notification settings.

Only fresh, verified account data can trigger alerts. Both quota windows are checked. A first reading below 10% produces one urgent alert; multiple windows are grouped into one notification. A new reset cycle or recovery above 25% rearms alerts. Clicking an alert opens the widget; it never consumes a reset credit. Deduplication records contain hashed account/workspace keys and window state, with no email or token. Delivery follows macOS settings and Focus mode. Checks run every 30 seconds while the app is running and the Mac is awake.

The refresh icon sits beside the last-sync time above the quota cards. Hover over it for synchronization details. The reset area remains the final primary action.

## Accounts, resets and privacy

Account data comes from the Codex login under the same `CODEX_HOME`. `CODEX_WIDGET_CLI` can select another CLI executable. The app uses `account/read`, `account/rateLimits/read`, and the official reset-credit consume method. Compatibility was checked with CLI `0.169.0-alpha.11.1`; these interfaces may change.

Exhausted quota does not mean signed out. With a verified current user and workspace and available reset credits, the reset button remains usable at 0%. Missing account metadata is cross-checked using the active `accountSession/list` session and the quota workspace. Transient quota errors retain previously verified data only while the identity and login source remain unchanged; reset eligibility expires when data becomes stale.

Remaining percentages are not exact token counts or API cash balances. Reset counts come from the backend, not an assumed monthly allowance. Confirming a reset may spend one real reset credit.

Authentication is handled by Codex. The app does not copy or store login tokens. Account identity is held in memory; preferences and pending reset identifiers are local. The app adds no independent telemetry, while Codex retains its own configuration.

## Contributing and releases

See [CONTRIBUTING.md](CONTRIBUTING.md), [SECURITY.md](SECURITY.md), and the [upload/release guide](docs/UPLOAD_GITHUB.md).

CI builds both architectures and runs offline self-tests on a matching runner. Pushing a `v` tag matching `VERSION` creates a draft Release; publishing it is a separate maintainer step. The workflows have not run remotely until the repository is uploaded.

Project code is MIT licensed. Astryx-derived theme values retain their original attribution; see [NOTICE.md](NOTICE.md) and [Astryx-LICENSE.txt](Astryx-LICENSE.txt).
