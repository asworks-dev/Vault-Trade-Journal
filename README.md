<div align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="src/assets/monogram-dark.png">
    <img src="src/assets/monogram-light.png" alt="Vault Trade" width="104">
  </picture>

  <h1>Vault Trade Journal</h1>

  <p><strong>A local-first trading journal for planning, logging and reviewing every trade.</strong></p>

  <p>
    <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0--only-2f855a?style=flat-square" alt="License: GPL-3.0-only"></a>
    <a href="https://github.com/asworks-dev/Vault-Trade-Journal/releases/tag/v3.1.3"><img src="https://img.shields.io/badge/release-3.1.3-0f766e?style=flat-square" alt="Release 3.1.3"></a>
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
    <img src="docs/screenshots/journal-light.png" alt="Trading Journal view with a monthly calendar and performance metrics" width="100%">
  </picture>
</p>
<p align="center"><sub><strong>Trading Journal</strong> — monthly calendar, weekly rollups and a full performance strip, in light or dark mode.</sub></p>

## Overview

Vault Trade Journal is a standalone desktop journal for Windows and the journal-only edition of Vault Trade. It keeps the calendar, performance metrics, consistency map, trade composer, playbook, all-time analysis and stock watchlist in one focused app: no broker connection, no Python runtime, no cloud account and no licensing gate.

> **No license key. No activation. No account. No subscription. No telemetry.**  
> Download it, open it, and start journaling.

- **Opens straight into the journal.** There is no license prompt, activation screen or license card in Settings.
- **Local-first by design.** Trades, strategies, watchlist items, screenshots and preferences live in a plain folder on your computer.
- **Backup and sync when you choose.** Export or restore the whole vault as one ZIP, or start an encrypted sync with another device on your network or by temporary QR invite, including across different networks (Wi-Fi or mobile data).
- **Free software.** Licensed under GPL-3.0-only, with full third-party notices.

## Screenshots

<p align="center"><sub>All screenshots show a fictional sample journal created for documentation. No personal or sample journal data is included in this repository, the installers or the source archive.</sub></p>

| All-Time Analysis · light | All-Time Analysis · dark |
| :---: | :---: |
| ![All-Time Analysis in light mode](docs/screenshots/analysis-light.png) | ![All-Time Analysis in dark mode](docs/screenshots/analysis-dark.png) |

| Playbook & Rules · light | Playbook & Rules · dark |
| :---: | :---: |
| ![Playbook & Rules in light mode](docs/screenshots/playbook-light.png) | ![Playbook & Rules in dark mode](docs/screenshots/playbook-dark.png) |

| Watchlist · light | Watchlist · dark |
| :---: | :---: |
| ![Watchlist in light mode](docs/screenshots/watchlist-light.png) | ![Watchlist in dark mode](docs/screenshots/watchlist-dark.png) |

| Sync with QR · light | Sync with QR · dark |
| :---: | :---: |
| ![QR invite sync dialog in light mode](docs/screenshots/sync-light.png) | ![QR invite sync dialog in dark mode](docs/screenshots/sync-dark.png) |

| Consistency · light | Consistency · dark |
| :---: | :---: |
| ![Consistency view in light mode](docs/screenshots/consistency-light.png) | ![Consistency view in dark mode](docs/screenshots/consistency-dark.png) |

| Settings · light | Settings · dark |
| :---: | :---: |
| ![Settings backup and about cards in light mode](docs/screenshots/settings-light.png) | ![Settings backup and about cards in dark mode](docs/screenshots/settings-dark.png) |

## Download

Get the latest release from [github.com/asworks-dev/Vault-Trade-Journal/releases/latest](https://github.com/asworks-dev/Vault-Trade-Journal/releases/latest).

| Release asset | What it is |
| --- | --- |
| `Vault-Trade-Journal-Setup-2.3.3.exe` | **Windows installer (EXE).** Per-user setup for Windows 10/11 x64. No administrator rights needed, and uninstalling keeps your journal data. |
| `Vault-Trade-Journal-2.3.3-win-x64.msi` | **Windows Installer (MSI).** Guided per-user installation package for Windows 10/11 x64, with desktop and Start menu shortcuts. |
| `Vault-Trade-Journal-2.3.3-win-x64.zip` | **Portable build.** Extract it anywhere and run `Vault Trade Journal.exe`; nothing to install. |
| `Vault-Trade-Journal-2.3.3-source.tar.gz` | **Desktop source snapshot.** Clean `git archive` of tag `v3.1.3` (desktop app 2.3.3); no `node_modules`, build output, local data or development files. |
| `Vault-Trade-Journal-Mobile-3.1.3.apk` | **Android app (APK).** Flutter build 3.1.3 (version code 7) for Android phones. |
| `Vault-Trade-Journal-Mobile-3.1.3-source.tar.gz` | **Mobile source snapshot (tar.gz).** Clean `git archive` of `vault-trade-flutter/` at tag `v3.1.3`; unpack with `tar -xzf`. |
| `Vault-Trade-Journal-Mobile-3.1.3-source.zip` | **Mobile source snapshot (ZIP for Windows).** The same `vault-trade-flutter/` tree as the tarball, zipped for Windows Explorer. |
| `SHA256SUMS.txt` | **Checksums.** SHA-256 hashes for every file in the release, including the mobile app and both mobile source archives. |

**First launch**

1. Run the EXE or MSI installer, or extract the portable ZIP and run `Vault Trade Journal.exe`.
2. The journal opens empty with **“Your first trade starts here.”** Choose **Record your first trade** and the composer opens directly.
3. Add your first trade. The calendar, metrics, consistency map and all-time analysis fill in from there.

The Windows builds are not code-signed, so SmartScreen may ask you to confirm the first launch. To check a download, compare its hash with `SHA256SUMS.txt`:

```powershell
Get-FileHash .\Vault-Trade-Journal-Setup-2.3.3.exe -Algorithm SHA256
Get-FileHash .\Vault-Trade-Journal-2.3.3-win-x64.msi -Algorithm SHA256
```

## Mobile app (Android)

The Flutter phone app lives in [`vault-trade-flutter/`](vault-trade-flutter) and uses the same vault files and encrypted sync protocol as the desktop app. It has the desktop calendar with a week column and `1W/1L` day badges, week and month deep analysis, desktop-style PDF exports, the Playbook, all-time Analysis, Consistency map, Watchlist, phone reminders that arrive with the app closed or the phone locked, backup (the ZIP is saved to the folder you choose in the system file picker), LAN sync and QR sync that also works across different networks, and an obsidian dark theme.

<p align="center">
  <img src="vault-trade-flutter/docs/screenshots/journal-calendar.png" alt="Mobile journal calendar with week column and W/L badges" width="24%">
  <img src="vault-trade-flutter/docs/screenshots/journal-obsidian.png" alt="Mobile journal in obsidian dark mode" width="24%">
  <img src="vault-trade-flutter/docs/screenshots/week-analysis.png" alt="Mobile week deep analysis" width="24%">
  <img src="vault-trade-flutter/docs/screenshots/watchlist.png" alt="Mobile watchlist" width="24%">
</p>

- **Android APK:** [Vault-Trade-Journal-Mobile-3.1.3.apk](https://github.com/asworks-dev/Vault-Trade-Journal/releases/download/v3.1.3/Vault-Trade-Journal-Mobile-3.1.3.apk) (81.1 MB)
- **Mobile source archive (tar.gz):** [Vault-Trade-Journal-Mobile-3.1.3-source.tar.gz](https://github.com/asworks-dev/Vault-Trade-Journal/releases/download/v3.1.3/Vault-Trade-Journal-Mobile-3.1.3-source.tar.gz)
- **Mobile source archive (ZIP for Windows):** [Vault-Trade-Journal-Mobile-3.1.3-source.zip](https://github.com/asworks-dev/Vault-Trade-Journal/releases/download/v3.1.3/Vault-Trade-Journal-Mobile-3.1.3-source.zip)
- **SHA-256 checksum:** [SHA256SUMS.txt](https://github.com/asworks-dev/Vault-Trade-Journal/releases/download/v3.1.3/SHA256SUMS.txt)
- **Source and build steps:** [`vault-trade-flutter/README.md`](vault-trade-flutter/README.md)

The APK is signed with the Flutter debug keystore. It installs on a phone but is not Play Store signed. Allow installs from this source on your phone when asked.

## Features

- **Trading Journal.** A monthly calendar with daily P&L, weekly rollups, week analysis and a month deep-dive. Switch the metrics strip between month, week, day and all-time periods.
- **Performance metrics.** Net P&L, win rate, profit factor, average win, average loss and total trades, calculated from your recorded results.
- **Playbook & Rules.** Build a strategy library with a thesis, market profile, rule sections, a pre-trade checklist and reference screenshots. Create, edit, delete and share any strategy as a PDF.
- **All-Time Analysis.** Review your full history or a 12-month, 90-day or 30-day window with net P&L, expectancy, drawdown, recovery factor, best and worst day, equity curve, outcome mix, monthly and weekday rhythm, streaks, R-multiple buckets and a symbol leaderboard. Export any range as a PDF.
- **Watchlist.** Track stocks through Planned, Watching, Entered, Exited and Passed states with bias, session, catalyst, review date, entry/stop/take-profit/exit levels, triggers, notes and screenshots. Search, filter, sort, pin and export the list or a stock sheet as a PDF.
- **Watchlist reminders.** Set a reminder on any stock with a local date, time and optional note. The desktop app checks the clock in its main process, keeps running in the notification-area tray when you close the window, and shows a native Windows notification even when the window is hidden; the phone app sends a local device notification at the set time even when the app is closed or the phone is locked. Both use the same five reminder fields, so a reminder set on one device syncs and backs up to the other. **Settings → Reminders & alerts → Test alert** checks desktop notifications; **Settings → Phone reminders** on the phone sends a test notification and opens the system notification settings when alerts are blocked. See [docs/reminders.md](docs/reminders.md).
- **Consistency map.** A full-year activity heat map with previous and next year browsing, so your history keeps working year after year.
- **Trade composer.** Record the signed result, symbol, entry price, stop loss, shares, percentage of the move captured, up to ten take-profit targets, entry and exit times and notes. The highest target is the exit price; leave risk/reward empty and it is calculated from entry, stop loss and the highest target. The journal uses a long-only trade model.
- **Screenshots.** Attach multiple screenshots to a trade or reference image by file picker, drag and drop or paste (PNG, JPEG or WebP, up to 8 MB each). Open the full-screen gallery and move through images with the arrow keys.
- **Backup & restore.** Use **Settings → Export ZIP** to save trades, strategies, watchlist items (including their reminder fields), settings and screenshots in one archive, and **Import ZIP** to bring them to another machine. On the phone app, **Backup → Export full vault** opens the system save dialog so you choose the folder (for example Downloads or a Documents folder) and the ZIP is written there; **Restore a backup** opens the system file picker. Importing adds new items, keeps existing rows, and merges reminder fields on a stock that exists on both sides. **Settings → Backup & restore → Load sample data** fills a sample December 2026 (every weekday, 46 trades), three strategies and six watchlist stocks with notes and three upcoming reminders.
- **Sync & QR invites.** Open **Sync** to find Vault Trade devices on the same network and pair only when both sides select each other. Open **QR invite** to show a short single-use, five-minute invite (only `sid`, `tok`, `exp` and `fp`, about 145 characters) immediately, or scan one with the in-app camera, a QR image, or paste its link. On the desktop host, **Copy invite link** copies the link and the guest has a paste field, so pairing does not depend on a camera. QR sync works on the same Wi-Fi **and across different networks** (a PC on one router and a phone on mobile data, or two phones on different providers): on the same network the guest finds the host with a UDP probe on port 47823, and across networks it falls back to built-in MQTT-over-TLS relays (EMQX and HiveMQ public test brokers) that connect in the background with a hard 6-second timeout. The relays only see a random session topic and end-to-end encrypted envelopes; the invite token and vault data never leave the two devices in readable form. A newer invite with extra fields still pairs with an older app because unknown fields are ignored. During a QR transfer both devices show the same 6-character safety code to compare; Same-Network sync does not show it because both sides already confirm the device. These public brokers are best-effort test services with no uptime guarantee, so for sensitive data use your own relay (see below). When a phone scans a phone invite with its system camera (`vaulttrade://pair`), the app opens its Sync approval screen, and when a phone approves a desktop invite the desktop app brings its sync window forward with a system notification. Vault data travels end to end encrypted (ECDH P-256, HKDF-SHA-256, AES-256-GCM); the QR code contains only the invite, never trades or screenshots. Secrets are wiped on completion, cancellation or expiry. See [docs/sync-protocol.md](docs/sync-protocol.md) for the protocol and security checklist, and [`scripts/sync-relay.mjs`](scripts/sync-relay.mjs) for the optional self-hosted relay.
- **Light and dark themes.** A new journal opens in the light theme; the header switch remembers your choice. Display currency offers 155 ISO 4217 currencies, from US Dollar and Euro to Albanian Lek (ALL), Japanese Yen, Indian Rupee, Nigerian Naira, Kazakhstani Tenge and the Gulf dinars, and labels amounts with the currency symbol without converting them. Watchlist visibility is configurable in Settings.
- **Keyboard and focus polish.** Visible focus rings, `Esc` to close drawers and dialogs, reduced-motion support and 44 px minimum hit targets on primary controls.

## Your data

The desktop app keeps everything under `%APPDATA%\vault-trade-journal\vault\`:

```text
%APPDATA%\vault-trade-journal\
└── vault\
    ├── journal.json       trades, results, risk/reward, notes and dates
    ├── strategies.json    playbook strategies, rules and checklists
    ├── watchlist.json     watched stocks, levels, triggers and notes
    ├── settings.json      theme, display currency and sidebar pages
    └── screenshots\       images attached to trades and references
```

- **Nothing leaves your machine unless you start a sync or export.** There is no account, database, telemetry or activation record.
- **No key to recover.** There is no license file or activation state; the app runs and reinstalls without a key.
- **No background network activity.** A normal journal session makes no network requests. The packaged renderer runs under a strict `default-src 'none'` Content Security Policy. Sync is opt-in: Mode 1 talks directly to the device you select on your local network, and Mode 2 uses a UDP probe on the local network first and otherwise connects through an encrypted relay (the built-in MQTT-over-TLS relays, or your own relay when `VT_SYNC_RELAY` is set). Both transfers are end to end encrypted and stop when the sync window closes.
- **Secrets stay in memory.** Sync session IDs, invite tokens, key pairs and pairing data are generated per session, never written to the vault and wiped when a session ends.
- **Simple backups.** Use **Settings → Export ZIP** and **Import ZIP**, or copy the `vault` folder. Uninstalling the app leaves your journal folder in place.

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
npm run source:archive   # release/Vault-Trade-Journal-2.3.3-source.tar.gz from git HEAD
npm run checksums        # release/SHA256SUMS.txt for the EXE, MSI, ZIP and desktop source archive (the published SHA256SUMS.txt also lists the mobile APK and mobile source archives)
npm run verify
node scripts/verify-release.mjs assets
node scripts/verify-release.mjs runtime
```

`source:archive` requires a clean git working tree, so the tarball always matches the tagged commit. Only the Windows x64 builds (EXE and MSI installers, portable ZIP) are published as release builds; the Electron code also compiles on macOS and Linux, but those builds are not part of this release.

**QR sync across networks**

QR invites work directly when both devices share a Wi-Fi network. For different networks (PC on a home router, phone on mobile data, or two different routers), the QR invite also carries a small list of built-in MQTT-over-TLS relays (`broker.emqx.io` and `broker.hivemq.com`, port 8883). The guest tries the local addresses first and then the relays. Those two brokers are public test services without an uptime or privacy guarantee; they only ever receive a random session topic and encrypted envelopes, never the invite token or vault data. If you prefer your own relay, run the small store-and-forward relay on a server behind HTTPS and point both desktop apps at it:

```bash
PORT=8787 HOST=0.0.0.0 node scripts/sync-relay.mjs
# then start Vault Trade Journal with:
VT_SYNC_RELAY=https://relay.example.com
```

A self-hosted relay stores only opaque encrypted envelopes, session IDs and token hashes; it never sees the invite token or vault data, and it is used ahead of the built-in relays whenever an invite includes it. No API keys are required.

## Project structure

```text
electron/             Electron main process, preload bridge, local store, vault ZIP and sync service
shared/               Types, defaults, risk/reward, ZIP, playbook, watchlist and sync protocol helpers
src/                  React renderer: views, components, services and styles
build/                Application icon used by electron-builder
vault-trade-flutter/  Flutter mobile app for Android (same vault files and sync protocol)
licenses/             Third-party license texts
public/               Favicon
scripts/              Packaging, source archive, checksum, relay and verification scripts
docs/                 README screenshots, the sync protocol document and the reminders spec
```

## Tech stack

Electron 33, React 18, TypeScript 5, Vite 6, lucide-react, jsQR and qrcode-generator, with no UI framework and no cloud backend. Data is stored atomically as JSON files on disk. Exported PDFs embed Roboto and Roboto Mono so every viewer draws the same characters. See [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md) for bundled components and licenses.

## License

**GPL-3.0-only** — see [LICENSE](LICENSE) for the full text and [NOTICE](NOTICE) for the project notice.

Vault Trade Journal is free software: you can redistribute it and/or modify it under the terms of the GNU General Public License as published by the Free Software Foundation, version 3 only. It is distributed in the hope that it will be useful, but **without any warranty**, even the implied warranty of merchantability or fitness for a particular purpose.

GPL-3.0 is a strong copyleft license. You may use, study, share and modify the app, including for commercial purposes. If you distribute the app or a modified version, you must keep it under GPL-3.0-only, provide the corresponding source code, and preserve the copyright and license notices. GPL does not forbid copying; it forbids distributing copies or derivatives under proprietary terms.

Third-party components keep their own licenses; see [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md) and [`licenses/`](licenses).

## Credits

Designed and built by **AS Works** ([github.com/asworks-dev](https://github.com/asworks-dev)). Made with Electron, React, Vite, lucide-react, jsQR, qrcode-generator, Roboto and Roboto Mono. Vault Trade Journal is an independent project and is not affiliated with any broker, exchange or market-data provider.
