<div align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="src/assets/monogram-dark.png">
    <img src="src/assets/monogram-light.png" alt="Vault Trade" width="104">
  </picture>

  <h1>Vault Trade Journal</h1>

  <p><strong>A local-first trading journal for planning, logging and reviewing every trade.</strong></p>

  <p>
    <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0--only-2f855a?style=flat-square" alt="License: GPL-3.0-only"></a>
    <a href="https://github.com/asworks-dev/Vault-Trade-Journal/releases/tag/v2.0.0"><img src="https://img.shields.io/badge/release-2.0.0-0f766e?style=flat-square" alt="Release 2.0.0"></a>
    <img src="https://img.shields.io/badge/platform-Windows%20x64-334155?style=flat-square" alt="Platform: Windows x64">
  </p>

  <p>
    <a href="#download">Download</a> &nbsp;·&nbsp;
    <a href="#screenshots">Screenshots</a> &nbsp;·&nbsp;
    <a href="#features">Features</a> &nbsp;·&nbsp;
    <a href="#your-data">Your data</a> &nbsp;·&nbsp;
    <a href="#build-from-source">Build from source</a> &nbsp;·&nbsp;
    <a href="#license">License</a>
  </p>
</div>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/journal-dark.png">
    <img src="docs/screenshots/journal-light.png" alt="Trading Journal view in light mode with a monthly calendar and performance metrics" width="100%">
  </picture>
</p>
<p align="center"><sub><strong>Trading Journal</strong> — monthly calendar, weekly rollups and a full performance strip, in light or dark mode.</sub></p>

## Overview

Vault Trade Journal is a standalone desktop journal for Windows and the journal-only edition of Vault Trade. It keeps the calendar, performance metrics, consistency map, trade composer and review tools in one focused app: no broker connection, no Python runtime, no cloud and no licensing gate.

> **No license key. No activation. No account. No subscription. No telemetry.**  
> Download it, open it, and start journaling.

- **Opens straight into the journal.** There is no license prompt, activation screen or license card in Settings.
- **Local-first by design.** Trades, screenshots and preferences live in a plain folder on your computer.
- **Free software.** Licensed under GPL-3.0-only, with full third-party notices.

## Screenshots

<p align="center"><sub>All screenshots show a fictional sample journal created for documentation. No personal or sample journal data is included in this repository, the installers or the source archive.</sub></p>

| Consistency · light | Consistency · dark |
| :---: | :---: |
| ![Consistency view in light mode](docs/screenshots/consistency-light.png) | ![Consistency view in dark mode](docs/screenshots/consistency-dark.png) |

| Settings · light | Settings · dark |
| :---: | :---: |
| ![Settings view in light mode](docs/screenshots/settings-light.png) | ![Settings view in dark mode](docs/screenshots/settings-dark.png) |

## Download

Get the latest release from [github.com/asworks-dev/Vault-Trade-Journal/releases/latest](https://github.com/asworks-dev/Vault-Trade-Journal/releases/latest).

| Release asset | What it is |
| --- | --- |
| `Vault-Trade-Journal-Setup-2.0.0.exe` | **Windows installer (EXE).** Per-user setup for Windows 10/11 x64. No administrator rights needed, and uninstalling keeps your journal data. |
| `Vault-Trade-Journal-2.0.0-win-x64.msi` | **Windows Installer (MSI).** Guided per-user installation package for Windows 10/11 x64, with desktop and Start menu shortcuts. |
| `Vault-Trade-Journal-2.0.0-win-x64.zip` | **Portable build.** Extract it anywhere and run `Vault Trade Journal.exe`; nothing to install. |
| `Vault-Trade-Journal-2.0.0-source.tar.gz` | **Source snapshot.** Clean `git archive` of tag `v2.0.0`; no `node_modules`, build output, local scratch files or journal data. |
| `SHA256SUMS.txt` | **Checksums.** SHA-256 hashes for the four files above. |

**First launch**

1. Run the EXE or MSI installer, or extract the portable ZIP and run `Vault Trade Journal.exe`.
2. The journal opens empty with **“Your first trade starts here.”** Choose **Record your first trade** and the composer opens directly.
3. Add your first trade. The calendar, metrics and consistency map fill in from there.

The Windows builds are not code-signed, so SmartScreen may ask you to confirm the first launch. To check a download, compare its hash with `SHA256SUMS.txt`:

```powershell
Get-FileHash .\Vault-Trade-Journal-Setup-2.0.0.exe -Algorithm SHA256
Get-FileHash .\Vault-Trade-Journal-2.0.0-win-x64.msi -Algorithm SHA256
```

## Features

- **Trading Journal.** A monthly calendar with daily P&L, weekly rollups, week analysis and a month deep-dive. Switch the metrics strip between month, week, day and all-time periods.
- **Performance metrics.** Net P&L, win rate, profit factor, average win, average loss and total trades, calculated from your recorded results.
- **Consistency map.** A full-year activity heat map with previous and next year browsing, so your history keeps working year after year.
- **Trade composer.** Record the signed result, symbol, entry price, stop loss, shares, percentage of the move captured, up to ten take-profit targets, entry and exit times and notes. The highest target is the exit price; leave risk/reward empty and it is calculated from entry, stop loss and the highest target. The journal uses a long-only trade model.
- **Screenshots.** Attach multiple screenshots to a trade by file picker, drag and drop or paste (PNG, JPEG or WebP, up to 8 MB each). Open the full-screen gallery and move through images with the arrow keys.
- **Light and dark themes.** A new journal opens in the light theme; the header switch remembers your choice. Display currency is configurable in Settings.
- **Export and import.** Export the journal and its screenshots to a folder, or import a journal folder on another machine. Imports merge without duplicating existing trades.
- **Keyboard and focus polish.** Visible focus rings, `Esc` to close drawers and dialogs, reduced-motion support and 44 px minimum hit targets on primary controls.

## Your data

The desktop app keeps everything under `%APPDATA%\vault-trade-journal\vault\`:

```text
%APPDATA%\vault-trade-journal\
└── vault\
    ├── journal.json     trades, results, risk/reward, notes and dates
    ├── settings.json    theme and display currency
    └── screenshots\     images attached to trades
```

- **Nothing leaves your machine.** There is no account, database, cloud sync, telemetry or activation record.
- **No key to recover.** There is no license file or activation state; the app runs and reinstalls without a key.
- **No network surface.** The packaged app's Content Security Policy is `default-src 'none'`; it makes no outbound network requests.
- **Simple backups.** Copy the `vault` folder or use **Settings → Export folder**. To move to another computer, import that folder there.
- **Safe uninstall.** Uninstalling the app leaves your journal folder in place.

## Build from source

**Requirements:** Node.js 20 or newer, npm 10 or newer, and Windows 10/11 x64 for the Windows release build. The release was verified with Node.js 24 and npm 11.

```bash
npm ci
npm run dev:web   # renderer-only preview at http://127.0.0.1:5174 (localStorage)
npm run dev       # Electron + Vite development app
npm run build     # typecheck, renderer bundle and Electron main process
npm run make      # typecheck + build + EXE installer, MSI installer and portable ZIP in release/
npm run verify    # source, documentation and build checks (run after npm run build)
```

`npm run make` writes the Windows EXE installer, MSI installer and portable ZIP to `release/`. The packaging script seeds electron-builder's Windows tools in the local cache, so it works on a normal account without Developer Mode or symbolic-link privileges.

**Release snapshot**

```bash
npm run make
npm run source:archive   # release/Vault-Trade-Journal-2.0.0-source.tar.gz from git HEAD
npm run checksums        # release/SHA256SUMS.txt for the EXE, MSI, ZIP and source archive
npm run verify
```

`source:archive` requires a clean git working tree, so the tarball always matches the tagged commit. Only the Windows x64 builds (EXE and MSI installers, portable ZIP) are published as release builds; the Electron code also compiles on macOS and Linux, but those builds are not part of this release.

## Project structure

```text
electron/      Electron main process, preload bridge and local journal store
shared/        Types, defaults, risk/reward and currency helpers used by both sides
src/           React renderer: views, components, services and styles
build/         Application icon used by electron-builder
licenses/      Third-party license texts
public/        Favicon
scripts/       Packaging, source archive, checksum and verification scripts
docs/          README screenshots and release documentation
```

## Tech stack

Electron 33, React 18, TypeScript 5, Vite 6 and lucide-react, with no UI framework and no runtime network layer. Data is stored atomically as JSON files on disk. See [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md) for bundled components and licenses.

## License

**GPL-3.0-only** — see [LICENSE](LICENSE) for the full text and [NOTICE](NOTICE) for the project notice.

Vault Trade Journal is free software: you can redistribute it and/or modify it under the terms of the GNU General Public License as published by the Free Software Foundation, version 3 only. It is distributed in the hope that it will be useful, but **without any warranty**, even the implied warranty of merchantability or fitness for a particular purpose.

GPL-3.0 is a strong copyleft license. You may use, study, share and modify the app, including for commercial purposes. If you distribute the app or a modified version, you must keep it under GPL-3.0-only, provide the corresponding source code, and preserve the copyright and license notices. GPL does not forbid copying; it forbids distributing copies or derivatives under proprietary terms.

Third-party components keep their own licenses; see [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md) and [`licenses/`](licenses).

## Credits

Designed and built by **AS Works** ([github.com/asworks-dev](https://github.com/asworks-dev)). Made with Electron, React, Vite and lucide-react. Vault Trade Journal is an independent project and is not affiliated with any broker, exchange or market-data provider.
