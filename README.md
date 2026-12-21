<p align="center">
  <img src="docs/photos/hero.png" alt="Vault Trade Journal — desktop trading journal with journal, playbook, all-time analysis, consistency map, watchlist, encrypted sync and settings" width="100%">
</p>

<div align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="src/assets/monogram-dark.png">
    <img src="src/assets/monogram-light.png" alt="Vault Trade" width="104">
  </picture>

  <h1>Vault Trade Journal</h1>

  <p><strong>A local-first trading journal for planning, logging and reviewing every trade.</strong></p>

  <p>
    <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0--only-2f855a?style=flat-square" alt="License: GPL-3.0-only"></a>
    <a href="https://github.com/asworks-dev/Vault-Trade-Journal/releases/tag/v3.1.6"><img src="https://img.shields.io/badge/release-3.1.6-0f766e?style=flat-square" alt="Release 3.1.6"></a>
    <img src="https://img.shields.io/badge/platform-Windows%20x64%20%C2%B7%20Android-334155?style=flat-square" alt="Platform: Windows x64 and Android">
  </p>

  <p>
    <a href="#download">Download</a> &nbsp;·&nbsp;
    <a href="#screenshots">Screenshots</a> &nbsp;·&nbsp;
    <a href="#mobile-app-android">Mobile app</a> &nbsp;·&nbsp;
    <a href="#features">Features</a> &nbsp;·&nbsp;
    <a href="#your-data">Your data</a> &nbsp;·&nbsp;
    <a href="#build-from-source">Build from source</a> &nbsp;·&nbsp;
    <a href="#license">License</a>
  </p>
</div>

## Overview

Vault Trade Journal is a standalone desktop journal for Windows and the journal-only edition of Vault Trade. It keeps the calendar, performance metrics, consistency map, trade composer, playbook, all-time analysis and stock watchlist in one focused app: no broker connection, no Python runtime, no cloud account and no licensing gate. The Android app in [`vault-trade-flutter/`](vault-trade-flutter) uses the same vault files, the same settings and the same encrypted sync protocol.

> **No license key. No activation. No account. No subscription. No telemetry.**
> Download it, open it, and start journaling.

- **Opens straight into the journal.** There is no license prompt, activation screen or license card in Settings.
- **Local-first by design.** Trades, strategies, watchlist items, screenshots and preferences — including your saved symbols — live in a plain folder on your computer or phone.
- **A fresh start whenever you want.** **Settings → Delete all data** erases the journal, playbook, watchlist, screenshots, reminders, backup copies, saved symbols and preferences after a confirmation, then opens an empty vault with the default settings.
- **Backup and sync when you choose.** Export or restore the whole vault as one ZIP, or start an encrypted sync with another device on your network or by temporary QR invite, including across different networks (Wi-Fi or mobile data).
- **Notifications you can hear.** Watchlist reminders arrive as native Windows notifications on the desktop and local device notifications on Android, now with the app's own notification sound.
- **Saved symbols for fast entry.** Save the tickers you trade and pick them from a small dropdown beside the Symbol field instead of typing them again for every trade.
- **Free software.** Licensed under GPL-3.0-only, with full third-party notices.

## Screenshots

<p align="center"><sub>All screenshots show a fictional sample journal created for documentation. No personal or sample journal data is included in this repository, the installers or the source archive.</sub></p>

### Trading Journal

The Trading Journal is the home page and the heart of the app. The metrics strip at the top shows six numbers for the period you choose — Net P&L, win rate, profit factor, average win, average loss and total trades — for the month, week, day or all time. Below it, the month calendar paints every trading day with its net result, the number of trades and a small `1W/1L` badge, adds a WEEK column with each week's net result and win rate, and closes with a month summary. Click a day to filter the trade log, click a week or the month summary to open the deep analysis for that period, or press **Add trade** to record a trade on the selected date. The strip, calendar and trade log all recalculate as you log.

<p align="center">
  <img src="docs/photos/trading-journal.png" alt="Trading Journal: monthly calendar, weekly rollups, P&amp;L metrics and the trade log" width="100%">
</p>
<p align="center"><sub><strong>Trading Journal</strong> — every trade in one calendar: daily P&amp;L, weekly rollups, the six-number performance strip and the trade log for the selected day.</sub></p>

<p align="center">
  <img src="docs/photos/journal-light.png" alt="Trading Journal in the light theme with the December 2026 calendar and WEEK column" width="100%">
</p>
<p align="center"><sub><strong>Trading Journal · light theme</strong> — the December 2026 calendar with green and red day cells, `1W/1L` badges, the metrics strip and the WEEK column.</sub></p>

<p align="center">
  <img src="docs/photos/journal-dark.png" alt="Trading Journal in the dark theme" width="100%">
</p>
<p align="center"><sub><strong>Trading Journal · dark theme</strong> — the same journal in the dark terminal palette, with the theme switch in the header.</sub></p>

### Trade ticket and saved symbols

The trade ticket is the form behind **Add trade**. It records the outcome and signed result, the symbol, entry price, stop loss, shares, the percentage of the move captured, up to ten take-profit targets, entry and exit times, notes and up to twelve screenshots. There is no separate exit price field: the highest take profit is the exit and drives the move, the planned R:R and the auto-calculated result. Leave the R:R empty and it is derived from entry, stop loss and the highest target. Old trades that only stored an exit price show it as their first take-profit target when edited.

Beside the Symbol field sits a compact dropdown of your **saved symbols**. Type a ticker, press the small **Save** button under the Symbol field, and it is kept in `settings.json`; next time open the dropdown and click the symbol to fill it in. The button shows **Saved** when the ticker is already in the list, and the same list travels to the phone through sync and ZIP backups.

### All-Time Analysis

All-Time Analysis reviews your full history or a rolling 12-month, 90-day or 30-day window. Twelve scorecard numbers cover net P&L, win rate, profit factor, average win and average loss, total trades, expectancy, max drawdown, recovery factor, best day, worst day and green days. Below them sit the equity curve with the drawdown band, the win/loss/breakeven outcome mix, month-by-month and weekday rhythm bars, streaks, R-multiple buckets, a symbol leaderboard and insight cards. Export any range as a PDF.

<p align="center">
  <img src="docs/photos/all-time-analysis.png" alt="All-Time Analysis: scorecard, equity curve, drawdown, outcome mix and symbol leaders" width="100%">
</p>
<p align="center"><sub><strong>All-Time Analysis</strong> — the lifetime scorecard, equity and drawdown curves, outcome mix, streaks and symbol leaders for all time or a rolling window.</sub></p>

<p align="center">
  <img src="docs/photos/analysis-light.png" alt="All-Time Analysis in the light theme" width="100%">
</p>
<p align="center"><sub><strong>All-Time Analysis · light theme</strong> — scorecard, equity curve, drawdown, outcome mix and month-by-month bars.</sub></p>

<p align="center">
  <img src="docs/photos/analysis-dark.png" alt="All-Time Analysis in the dark theme" width="100%">
</p>
<p align="center"><sub><strong>All-Time Analysis · dark theme</strong> — the twelve scorecard numbers, equity curve and drawdown in the dark palette.</sub></p>

### Consistency

Consistency turns your history into a full-year heat map. Every trading day is a square, coloured from light to deep green for a win, red for a loss or neutral for breakeven. The arrows browse other years so your history keeps working year after year. Month summaries show trading days, green days, red days, breakeven days and net P&L, and clicking a day opens its sheet with that day's trades and a link into the journal.

<p align="center">
  <img src="docs/photos/consistency.png" alt="Consistency map: full-year activity heat map with month summary" width="100%">
</p>
<p align="center"><sub><strong>Consistency map</strong> — a full-year heat map with month summaries, green and red day counts and a day sheet.</sub></p>

<p align="center">
  <img src="docs/photos/consistency-light.png" alt="Consistency view in the light theme" width="100%">
</p>
<p align="center"><sub><strong>Consistency · light theme</strong> — the year heat map, summary numbers and the selected day sheet.</sub></p>

<p align="center">
  <img src="docs/photos/consistency-dark.png" alt="Consistency view in the dark theme" width="100%">
</p>
<p align="center"><sub><strong>Consistency · dark theme</strong> — the same heat map and day sheet in the dark palette.</sub></p>

### Playbook & Rules

The Playbook is your strategy library. Each strategy keeps a name, a thesis, profile rows (markets, timeframes, session, direction, max trades per day and risk per trade), a pre-trade checklist, seven rule sections (entry, exit, risk, management, no-go, mindset and review) and reference screenshots. Create, edit, reorder or delete strategies, tick the checklist before a trade, and share any strategy as a PDF.

<p align="center">
  <img src="docs/photos/playbook.png" alt="Playbook: strategy selector, thesis, profile and pre-trade readiness" width="100%">
</p>
<p align="center"><sub><strong>Playbook &amp; Rules</strong> — each strategy with its thesis, market profile, rulebook, pre-trade checklist and reference screenshots.</sub></p>

<p align="center">
  <img src="docs/photos/playbook-light.png" alt="Playbook and Rules in the light theme" width="100%">
</p>
<p align="center"><sub><strong>Playbook &amp; Rules · light theme</strong> — the strategy selector, thesis, profile and pre-trade readiness bar.</sub></p>

<p align="center">
  <img src="docs/photos/playbook-dark.png" alt="Playbook and Rules in the dark theme" width="100%">
</p>
<p align="center"><sub><strong>Playbook &amp; Rules · dark theme</strong> — the rule sections, checklist and strategy editor in the dark palette.</sub></p>

### Watchlist

The Watchlist tracks the stocks you plan to trade. Every stock has a session, a status (Planned, Watching, Entered, Exited or Passed), bias, catalyst, review date, entry/stop/target/exit levels, triggers with checkboxes, notes with timestamps and reference screenshots. Search, filter, sort, pin and export the list or a single stock sheet as a PDF. Set a reminder with date, time and an optional note and the desktop app shows a native Windows notification with the app's own sound, also while it sits in the notification-area tray.

<p align="center">
  <img src="docs/photos/watchlist.png" alt="Watchlist stock detail: setup ladder, thesis, triggers and notes" width="100%">
</p>
<p align="center"><sub><strong>Watchlist</strong> — status summary strip, search and filters, pinned stock cards and a stock detail with entry, stop, target and exit levels, triggers, notes, reminders and charts.</sub></p>

<p align="center">
  <img src="docs/photos/watchlist-light.png" alt="Watchlist in the light theme" width="100%">
</p>
<p align="center"><sub><strong>Watchlist · light theme</strong> — the stock list with the status summary strip, search, filters and P&amp;L levels.</sub></p>

<p align="center">
  <img src="docs/photos/watchlist-dark.png" alt="Watchlist stock detail in the dark theme" width="100%">
</p>
<p align="center"><sub><strong>Watchlist · dark theme</strong> — the setup ladder, thesis, triggers and notes in the dark palette.</sub></p>

### Encrypted sync

Sync connects two Vault Trade devices with no account and no cloud storage. **Same network** lists the devices it finds on your Wi-Fi and pairs only when both sides confirm. **QR invite** shows a single-use, five-minute code that the other device scans with its camera or receives through **Copy invite link**. Both modes work on the same Wi-Fi and across different networks through encrypted relays, and all vault data travels end-to-end encrypted (ECDH P-256, HKDF-SHA-256, AES-256-GCM). Settings — theme, display currency, the Watchlist toggle and your saved symbols — travel only when **Include settings** is on.

<p align="center">
  <img src="docs/photos/sync.png" alt="Sync: nearby LAN sync and encrypted QR invite on the desktop app" width="100%">
</p>
<p align="center"><sub><strong>Encrypted sync</strong> — nearby LAN pairing or a short QR invite, with end-to-end encryption and no account.</sub></p>

<p align="center">
  <img src="docs/photos/sync-light.png" alt="QR invite sync dialog in the light theme" width="100%">
</p>
<p align="center"><sub><strong>Sync with QR · light theme</strong> — the QR invite dialog with Scan a QR code, Show my QR and the Include settings switch.</sub></p>

<p align="center">
  <img src="docs/photos/sync-dark.png" alt="QR invite sync dialog in the dark theme" width="100%">
</p>
<p align="center"><sub><strong>Sync with QR · dark theme</strong> — the same QR invite and nearby sync dialog in the dark palette.</sub></p>

### Settings

Settings holds everything that is not a trade. Switch between the light and dark themes, toggle the Watchlist page in the sidebar, send a test alert for reminders, pick the display currency from 155 ISO 4217 currencies, open the vault folder, export or import the whole vault as one ZIP, load the December 2026 sample vault, delete all data to start fresh, and read the version, scope, storage and license facts.

<p align="center">
  <img src="docs/photos/settings.png" alt="Settings: appearance, display currency, backup, reminders, start fresh and about" width="100%">
</p>
<p align="center"><sub><strong>Settings</strong> — appearance, display currency, watchlist reminders, backup and restore, delete all data and the about card.</sub></p>

<p align="center">
  <img src="docs/photos/settings-light-top.png" alt="Settings top cards in the light theme" width="100%">
</p>
<p align="center"><sub><strong>Settings · top cards (light theme)</strong> — appearance, watchlist visibility, Reminders &amp; alerts and display currency.</sub></p>

<p align="center">
  <img src="docs/photos/settings-dark-top.png" alt="Settings top cards in the dark theme" width="100%">
</p>
<p align="center"><sub><strong>Settings · top cards (dark theme)</strong> — the same cards in the dark palette.</sub></p>

<p align="center">
  <img src="docs/photos/settings-light-backup.png" alt="Settings backup card in the light theme" width="100%">
</p>
<p align="center"><sub><strong>Settings · backup and about (light theme)</strong> — the local data vault, Backup &amp; restore (Export ZIP, Import ZIP, Load sample data) and the about card.</sub></p>

## Download

Get the latest release from [github.com/asworks-dev/Vault-Trade-Journal/releases/latest](https://github.com/asworks-dev/Vault-Trade-Journal/releases/latest).

| Release asset | What it is |
| --- | --- |
| `Vault-Trade-Journal-Setup-2.3.6.exe` | **Windows installer (EXE).** Per-user setup for Windows 10/11 x64. No administrator rights needed, and uninstalling keeps your journal data. |
| `Vault-Trade-Journal-2.3.6-win-x64.msi` | **Windows Installer (MSI).** Guided per-user installation package for Windows 10/11 x64, with desktop and Start menu shortcuts. |
| `Vault-Trade-Journal-2.3.6-win-x64.zip` | **Portable build.** Extract it anywhere and run `Vault Trade Journal.exe`; nothing to install. |
| `Vault-Trade-Journal-2.3.6-source.tar.gz` | **Desktop source snapshot.** Clean `git archive` of tag `v3.1.6` (desktop app 2.3.6); no `node_modules`, build output, local data or development files. |
| `Vault-Trade-Journal-Mobile-3.1.6.apk` | **Android app (APK).** Flutter build 3.1.6 (version code 10) for Android phones. |
| `Vault-Trade-Journal-Mobile-3.1.6-source.tar.gz` | **Mobile source snapshot (tar.gz).** Clean `git archive` of `vault-trade-flutter/` at tag `v3.1.6`; unpack with `tar -xzf`. |
| `Vault-Trade-Journal-Mobile-3.1.6-source.zip` | **Mobile source snapshot (ZIP for Windows).** The same `vault-trade-flutter/` tree as the tarball, zipped for Windows Explorer. |
| `SHA256SUMS.txt` | **Checksums.** SHA-256 hashes for every file in the release, including the mobile app and both mobile source archives. |

**First launch**

1. Run the EXE or MSI installer, or extract the portable ZIP and run `Vault Trade Journal.exe`.
2. The journal opens empty with **“Your first trade starts here.”** Choose **Record your first trade** and the composer opens directly.
3. Add your first trade. The calendar, metrics, consistency map and all-time analysis fill in from there.

The Windows builds are not code-signed, so SmartScreen may ask you to confirm the first launch. To check a download, compare its hash with `SHA256SUMS.txt`:

```powershell
Get-FileHash .\Vault-Trade-Journal-Setup-2.3.6.exe -Algorithm SHA256
Get-FileHash .\Vault-Trade-Journal-2.3.6-win-x64.msi -Algorithm SHA256
```

## Mobile app (Android)

The Flutter phone app lives in [`vault-trade-flutter/`](vault-trade-flutter) and uses the same vault files and encrypted sync protocol as the desktop app. It has the desktop calendar with a week column and `1W/1L` day badges, week and month deep analysis, desktop-style PDF exports, the Playbook, all-time Analysis, Consistency map, Watchlist, phone reminders with the app's own notification sound, a tap-to-edit reminder time, saved symbols in the trade ticket, backup, LAN and QR sync that also works across different networks, an obsidian dark theme and **Settings → Delete all data**.

<p align="center">
  <img src="vault-trade-flutter/docs/photos/hero.png" alt="Vault Trade Journal for Android — five phone screens showing journal, analysis, playbook, watchlist and encrypted sync" width="100%">
</p>
<p align="center"><sub><strong>Vault Trade Journal for Android</strong> — the same journal, playbook, analysis, watchlist and encrypted sync, built for the phone.</sub></p>

- **Android APK:** [Vault-Trade-Journal-Mobile-3.1.6.apk](https://github.com/asworks-dev/Vault-Trade-Journal/releases/download/v3.1.6/Vault-Trade-Journal-Mobile-3.1.6.apk) (85 MB)
- **Mobile source archive (tar.gz):** [Vault-Trade-Journal-Mobile-3.1.6-source.tar.gz](https://github.com/asworks-dev/Vault-Trade-Journal/releases/download/v3.1.6/Vault-Trade-Journal-Mobile-3.1.6-source.tar.gz)
- **Mobile source archive (ZIP for Windows):** [Vault-Trade-Journal-Mobile-3.1.6-source.zip](https://github.com/asworks-dev/Vault-Trade-Journal/releases/download/v3.1.6/Vault-Trade-Journal-Mobile-3.1.6-source.zip)
- **SHA-256 checksum:** [SHA256SUMS.txt](https://github.com/asworks-dev/Vault-Trade-Journal/releases/download/v3.1.6/SHA256SUMS.txt)
- **Source and build steps:** [`vault-trade-flutter/README.md`](vault-trade-flutter/README.md)

The APK is signed with the Flutter debug keystore. It installs on a phone but is not Play Store signed. Allow installs from this source on your phone when asked.

### Every page on the phone

<table>
  <tr>
    <td align="center" width="50%"><img src="vault-trade-flutter/docs/photos/journal.png" alt="Journal — your trading month at a glance" width="100%"></td>
    <td align="center" width="50%"><img src="vault-trade-flutter/docs/photos/analysis.png" alt="Analysis — find your edge in the numbers" width="100%"></td>
  </tr>
  <tr>
    <td align="center" valign="top"><sub><strong>Journal</strong> — your trading month at a glance: calendar, week column and six metrics.</sub></td>
    <td align="center" valign="top"><sub><strong>Analysis</strong> — find your edge: scorecard, equity curve and drawdown.</sub></td>
  </tr>
</table>

<table>
  <tr>
    <td align="center" width="50%"><img src="vault-trade-flutter/docs/photos/consistency.png" alt="Consistency — show up every day" width="100%"></td>
    <td align="center" width="50%"><img src="vault-trade-flutter/docs/photos/playbook.png" alt="Playbook — trade by your own rules" width="100%"></td>
  </tr>
  <tr>
    <td align="center" valign="top"><sub><strong>Consistency</strong> — show up every day: heat map, streaks and best and worst day.</sub></td>
    <td align="center" valign="top"><sub><strong>Playbook</strong> — trade by your own rules: thesis, profile and pre-trade checklist.</sub></td>
  </tr>
</table>

<table>
  <tr>
    <td align="center" width="50%"><img src="vault-trade-flutter/docs/photos/watchlist.png" alt="Watchlist — plan before the open" width="100%"></td>
    <td align="center" width="50%"><img src="vault-trade-flutter/docs/photos/sync.png" alt="Sync — take your vault with you" width="100%"></td>
  </tr>
  <tr>
    <td align="center" valign="top"><sub><strong>Watchlist</strong> — plan before the open: setup ladder, thesis, triggers and notes.</sub></td>
    <td align="center" valign="top"><sub><strong>Sync</strong> — take your vault with you: nearby LAN pairing and QR invites.</sub></td>
  </tr>
</table>

### Journal and the trade ticket

The phone Journal has the same structure as the desktop page: a period switch (Month, Week, Day, All time), the six metrics (Net P&L, win rate, profit factor, average win, average loss and trades), a month calendar with each day's result and a `1W/1L` record, a scrollable WEEK column with each week's net and win rate, a month summary and the trade log. Tap a date to filter that day and add a trade on it; tap a week cell or the month summary to open the deep analysis for that week or month. The ticket records a long-only trade with the take-profit ladder always visible from the first target, **Add target** for up to ten targets, auto R:R, result, times, notes and up to twelve screenshots. Beside the Symbol field is the saved-symbols dropdown; the small **Save** button below it keeps the ticker for one-tap reuse next time. Every ticket and day log can be shared as a desktop-style PDF.

<table>
  <tr>
    <td align="center"><img src="vault-trade-flutter/docs/photos/01-journal-empty.png" alt="Empty journal with the first-trade prompt" width="100%"></td>
    <td align="center"><img src="vault-trade-flutter/docs/photos/04-journal-calendar.png" alt="Journal calendar with day results, week column and month metrics" width="100%"></td>
    <td align="center"><img src="vault-trade-flutter/docs/photos/05-journal-day-log.png" alt="Journal filtered to one day with the trade log" width="100%"></td>
  </tr>
  <tr>
    <td align="center" valign="top"><sub><strong>Empty journal</strong> — the first-run prompt leads straight to a new trade.</sub></td>
    <td align="center" valign="top"><sub><strong>Journal calendar</strong> — day results, 1W/1L badges, the week column and the metrics strip.</sub></td>
    <td align="center" valign="top"><sub><strong>Day log</strong> — one day filtered with its trades and totals.</sub></td>
  </tr>
</table>

<table>
  <tr>
    <td align="center"><img src="vault-trade-flutter/docs/photos/23-journal-obsidian.png" alt="Journal in the obsidian dark theme" width="100%"></td>
    <td align="center"><img src="vault-trade-flutter/docs/photos/03-trade-detail.png" alt="Trade ticket detail with execution levels, risk, reward and edit actions" width="100%"></td>
  </tr>
  <tr>
    <td align="center" valign="top"><sub><strong>Obsidian dark journal</strong> — the journal in the dark palette with turquoise accents.</sub></td>
    <td align="center" valign="top"><sub><strong>Trade ticket</strong> — execution levels, take-profit ladder, R:R, result, notes and screenshots.</sub></td>
  </tr>
</table>

### Analysis

Analysis opens on All time with a 12-month, 90-day or 30-day window. Twelve scorecard numbers, insight cards, an equity curve with tap-to-inspect trades, the win/loss split, month, weekday and time-of-day bars, streaks, R-multiple buckets and symbol leaders all sit on one page, and the whole report shares as a PDF. Week and month deep analyses open from the Journal and add six KPIs, a cumulative P&L chart, a win/loss donut, day-by-day bars, risk/reward stats and a symbol breakdown.

<table>
  <tr>
    <td align="center"><img src="vault-trade-flutter/docs/photos/06-week-analysis.png" alt="Week deep analysis with KPIs, P&amp;L chart, win/loss donut and day bars" width="100%"></td>
    <td align="center"><img src="vault-trade-flutter/docs/photos/07-month-analysis.png" alt="Month deep analysis with KPIs, equity chart and symbol breakdown" width="100%"></td>
    <td align="center"><img src="vault-trade-flutter/docs/photos/11-analysis.png" alt="All-time analysis with scorecard, equity curve and drawdown" width="100%"></td>
  </tr>
  <tr>
    <td align="center" valign="top"><sub><strong>Week deep analysis</strong> — six KPIs, cumulative P&amp;L chart, win/loss donut and day bars.</sub></td>
    <td align="center" valign="top"><sub><strong>Month deep analysis</strong> — KPIs, equity chart and symbol breakdown.</sub></td>
    <td align="center" valign="top"><sub><strong>All-time analysis</strong> — scorecard, equity curve and drawdown.</sub></td>
  </tr>
</table>

<table>
  <tr>
    <td align="center"><img src="vault-trade-flutter/docs/photos/12-analysis-edge.png" alt="Analysis edge cards and symbol leaders" width="100%"></td>
  </tr>
  <tr>
    <td align="center" valign="top"><sub><strong>Analysis edge</strong> — insight cards, streaks and symbol leaders.</sub></td>
  </tr>
</table>

### Consistency and Playbook

Consistency has a year map and a month map, summary stats, a tappable day sheet that opens the journal for that date and PDF sharing. The Playbook holds your strategies: a selector, the thesis, profile rows, a pre-trade checklist, seven rule sections (entry, exit, risk, management, no-go, mindset and review) and reference screenshots, with PDF sharing for every strategy.

<table>
  <tr>
    <td align="center"><img src="vault-trade-flutter/docs/photos/13-consistency-year.png" alt="Consistency year heat map" width="100%"></td>
    <td align="center"><img src="vault-trade-flutter/docs/photos/14-consistency-month.png" alt="Consistency month view with summary stats" width="100%"></td>
    <td align="center"><img src="vault-trade-flutter/docs/photos/08-playbook.png" alt="Playbook strategy ledger" width="100%"></td>
  </tr>
  <tr>
    <td align="center" valign="top"><sub><strong>Consistency · year</strong> — the year heat map, month strip and day sheet.</sub></td>
    <td align="center" valign="top"><sub><strong>Consistency · month</strong> — the month map with stats and the best streak.</sub></td>
    <td align="center" valign="top"><sub><strong>Playbook</strong> — the strategy ledger with thesis, profile and readiness bar.</sub></td>
  </tr>
</table>

<table>
  <tr>
    <td align="center"><img src="vault-trade-flutter/docs/photos/09-playbook-ledger.png" alt="Playbook rule ledger with strategy sections" width="100%"></td>
    <td align="center"><img src="vault-trade-flutter/docs/photos/10-playbook-editor.png" alt="Playbook strategy editor with checklist and rule sections" width="100%"></td>
  </tr>
  <tr>
    <td align="center" valign="top"><sub><strong>Playbook rules</strong> — each rule section in its own card, ticked off before a trade.</sub></td>
    <td align="center" valign="top"><sub><strong>Strategy editor</strong> — thesis, profile, checklist and every rule section.</sub></td>
  </tr>
</table>

### Watchlist and phone reminders

The phone Watchlist has a status summary strip, upcoming reminders, search, three dropdown filters (session, status and sort), pinned stocks with inline session and status dropdowns, and a stock detail with the price ladder, thesis, triggers, notes, screenshots, reminder switch, reminder time and PDF sharing. Tap the reminder time, pick the date, pick the time and it is saved and rescheduled. Reminders arrive as local device notifications with the app's own sound, even when the app is closed or the phone is locked, and the five reminder fields sync and back up to the desktop app.

<table>
  <tr>
    <td align="center"><img src="vault-trade-flutter/docs/photos/15-watchlist.png" alt="Watchlist with status summary strip, filters and stock cards" width="100%"></td>
    <td align="center"><img src="vault-trade-flutter/docs/photos/16-watch-detail.png" alt="Stock detail with setup ladder, thesis, triggers and notes" width="100%"></td>
    <td align="center"><img src="vault-trade-flutter/docs/photos/17-watch-reminder.png" alt="Edit stock screen with price ladder, thesis and triggers" width="100%"></td>
  </tr>
  <tr>
    <td align="center" valign="top"><sub><strong>Watchlist</strong> — status summary strip, search, filters and stock cards.</sub></td>
    <td align="center" valign="top"><sub><strong>Stock detail</strong> — price ladder, thesis, triggers and notes.</sub></td>
    <td align="center" valign="top"><sub><strong>Edit stock</strong> — reminder date, time, note, levels and charts.</sub></td>
  </tr>
</table>

### Settings, backup and sync on the phone

Settings switches the Daylight and Obsidian themes, picks the display currency, toggles the Watchlist tab, sends a reminder test, exports the vault as a ZIP through the system save dialog, restores a backup, opens the PDF exports, shows the local vault facts and **Delete all data** under Start fresh. Backup is one screen for export, import and sample data. Sync pairs nearby devices on the same Wi-Fi or shows a single-use QR invite that also works across different networks, with end-to-end encryption on every transfer.

<table>
  <tr>
    <td align="center"><img src="vault-trade-flutter/docs/photos/18-settings.png" alt="Settings with appearance, preferences and backup actions" width="100%"></td>
    <td align="center"><img src="vault-trade-flutter/docs/photos/19-settings-vault.png" alt="Settings vault facts and start fresh section" width="100%"></td>
    <td align="center"><img src="vault-trade-flutter/docs/photos/22-backup.png" alt="Backup screen for export, import and sample data" width="100%"></td>
  </tr>
  <tr>
    <td align="center" valign="top"><sub><strong>Settings</strong> — appearance, preferences and PDF exports.</sub></td>
    <td align="center" valign="top"><sub><strong>Your vault</strong> — local vault facts and Start fresh.</sub></td>
    <td align="center" valign="top"><sub><strong>Backup</strong> — export the full vault, restore a backup or load sample data.</sub></td>
  </tr>
</table>

<table>
  <tr>
    <td align="center"><img src="vault-trade-flutter/docs/photos/20-sync-lan.png" alt="Sync nearby on the local network" width="100%"></td>
    <td align="center"><img src="vault-trade-flutter/docs/photos/21-sync-qr.png" alt="Sync with a QR invite, end-to-end encrypted" width="100%"></td>
  </tr>
  <tr>
    <td align="center" valign="top"><sub><strong>Nearby (LAN) sync</strong> — pair devices on the same Wi-Fi after both sides confirm.</sub></td>
    <td align="center" valign="top"><sub><strong>QR invite sync</strong> — a single-use five-minute code, end-to-end encrypted, also across networks.</sub></td>
  </tr>
</table>

## Features

- **Trading Journal.** A monthly calendar with daily P&L, weekly rollups, week analysis and a month deep-dive. Switch the metrics strip between month, week, day and all-time periods.
- **Performance metrics.** Net P&L, win rate, profit factor, average win, average loss and total trades, calculated from your recorded results.
- **Playbook & Rules.** Build a strategy library with a thesis, market profile, rule sections, a pre-trade checklist and reference screenshots. Create, edit, delete and share any strategy as a PDF.
- **All-Time Analysis.** Review your full history or a 12-month, 90-day or 30-day window with net P&L, expectancy, drawdown, recovery factor, best and worst day, equity curve, outcome mix, monthly and weekday rhythm, streaks, R-multiple buckets and a symbol leaderboard. Export any range as a PDF.
- **Watchlist.** Track stocks through Planned, Watching, Entered, Exited and Passed states with bias, session, catalyst, review date, entry/stop/take-profit/exit levels, triggers, notes and screenshots. Search, filter, sort, pin and export the list or a stock sheet as a PDF.
- **Saved symbols.** In the trade form on desktop and Android, type a ticker and press **Save** under the Symbol field to keep it. Next time open the small dropdown beside the Symbol field and click the symbol to fill it in. The list is stored in `settings.json` as `savedSymbols` (up to 60 symbols, sorted A–Z), shows **Saved** when the current ticker is already on the list, and travels through sync and ZIP backups with the other settings. The desktop ticket accepts 1–6 letters and only offers saved symbols it accepts; the phone accepts up to 12 characters (letters, digits, `.` or `-`).
- **Watchlist reminders.** Set a reminder on any stock with a local date, time and optional note. The desktop app checks the clock in its main process, keeps running in the notification-area tray when you close the window, and shows a native Windows notification even when the window is hidden; the phone app sends a local device notification at the set time even when the app is closed or the phone is locked. Both use the same five reminder fields, so a reminder set on one device syncs and backs up to the other. **Settings → Reminders & alerts → Test alert** checks desktop notifications; **Settings → Phone reminders** on the phone sends a test notification and opens the system notification settings when alerts are blocked. See [docs/reminders.md](docs/reminders.md).
- **Notification sound.** Every app notification on desktop and Android plays the app's own sound (`notification.mp3`). The Windows toast stays silent and the desktop renderer plays the bundled clip for reminders, test alerts and sync requests, also while the window sits in the tray. Android uses a dedicated notification channel with the bundled raw sound. Notification sounds follow the phone's and Windows' media volume and mute settings.
- **Quick reminder time edit (Android).** Tap the reminder time on a stock's detail screen, pick the date, pick the time and it is saved and rescheduled. The full **Edit reminder** screen is still there for the note and the other fields.
- **Consistency map.** A full-year activity heat map with previous and next year browsing, so your history keeps working year after year.
- **Trade composer.** Record the signed result, symbol, entry price, stop loss, shares, percentage of the move captured, up to ten take-profit targets, entry and exit times and notes. The first take-profit field is always shown (desktop and Android), **Add target** adds more, and the highest target is the exit price — there is no separate exit price field. Leave risk/reward empty and it is calculated from entry, stop loss and the highest target. Old trades saved with only an exit price keep that price as their first take-profit target when edited. The journal uses a long-only trade model.
- **Screenshots.** Attach multiple screenshots to a trade or reference image by file picker, drag and drop or paste (PNG, JPEG or WebP, up to 8 MB each). Open the full-screen gallery and move through images with the arrow keys.
- **Backup & restore.** Use **Settings → Export ZIP** to save trades, strategies, watchlist items (including their reminder fields), settings (including saved symbols) and screenshots in one archive, and **Import ZIP** to bring them to another machine. On the phone app, **Backup → Export full vault** opens the system save dialog so you choose the folder (for example Downloads or a Documents folder) and the ZIP is written there; **Restore a backup** opens the system file picker. Importing adds new items, keeps existing rows, and merges reminder fields on a stock that exists on both sides. **Settings → Backup & restore → Load sample data** fills a sample December 2026 (every weekday, 46 trades), three strategies and six watchlist stocks with notes and three upcoming reminders.
- **Delete all data.** In **Settings → Start fresh → Delete all data** (desktop and Android) you can wipe everything and begin again: after a confirmation that lists what will go, the app removes every trade, strategy, watchlist stock, reminder, attached screenshot, exported copy and backup scratch file, cancels scheduled reminders and resets the theme, display currency, watchlist preference and saved symbols to their defaults. The journal opens empty again. Any running sync is stopped first, and the action cannot be undone — export a ZIP backup first if you may want your history later.
- **Sync & QR invites.** Open **Sync** to find Vault Trade devices on the same network and pair only when both sides select each other. Open **QR invite** to show a single-use, five-minute invite (only the session, token, expiry, key fingerprint and this computer's LAN addresses) immediately, or scan one with the in-app camera, a QR image, or paste its link. On the desktop host, **Copy invite link** copies the link and the guest has a paste field, so pairing does not depend on a camera. QR sync works on the same Wi-Fi **and across different networks** (a PC on one router and a phone on mobile data, or two phones on different providers): on the same network the guest connects straight to the LAN addresses in the QR (older invites fall back to a UDP probe on port 47823), and across networks — or when the local network is blocked — the guest tries built-in MQTT-over-TLS relays (EMQX and HiveMQ public test brokers) in parallel over IPv4, with a hard 6-second round timeout and up to 24 seconds of retries. The relays only see a random session topic and end-to-end encrypted envelopes; the invite token and vault data never leave the two devices in readable form. A newer invite with extra fields still pairs with an older app because unknown fields are ignored. During a QR transfer both devices show the same 6-character safety code to compare; Same-Network sync does not show it because both sides already confirm the device. These public brokers are best-effort test services with no uptime guarantee, so for sensitive data use your own relay (see below). When a phone scans a phone invite with its system camera (`vaulttrade://pair`), the app opens its Sync approval screen, and when a phone approves a desktop invite the desktop app brings its sync window forward with a system notification. Vault data travels end to end encrypted (ECDH P-256, HKDF-SHA-256, AES-256-GCM); the QR code contains only the invite, never trades or screenshots. Secrets are wiped on completion, cancellation or expiry. See [docs/sync-protocol.md](docs/sync-protocol.md).
- **Light and dark themes.** A new journal opens in the light theme; the header switch remembers your choice. Display currency offers 155 ISO 4217 currencies, from US Dollar and Euro to Albanian Lek (ALL), Japanese Yen, Indian Rupee, Nigerian Naira, Kazakhstani Tenge and the Gulf dinars, and labels amounts with the currency symbol without converting them. Watchlist visibility is configurable in Settings.
- **Keyboard and focus polish.** Visible focus rings, `Esc` to close drawers and dialogs, reduced-motion support and 44 px minimum hit targets on primary controls.

## Your data

The desktop app keeps everything under `%APPDATA%\vault-trade-journal\vault\`:

```text
%APPDATA%\vault-trade-journal\
└── vault\
    ├── journal.json       trades, results, risk/reward, notes and dates
    ├── strategies.json    playbook strategies, rules and checklists
    ├── watchlist.json     watched stocks, levels, triggers, reminders and notes
    ├── settings.json      theme, display currency, sidebar pages and saved symbols
    └── screenshots\       images attached to trades and references
```

- **Nothing leaves your machine unless you start a sync or export.** There is no account, database, telemetry or activation record.
- **No key to recover.** There is no license file or activation state; the app runs and reinstalls without a key.
- **No background network activity.** A normal journal session makes no network requests. The packaged renderer runs under a strict `default-src 'none'` Content Security Policy (it allows only the app's own bundled files, local screenshot images and the bundled notification sound). Sync is opt-in: Mode 1 talks directly to the device you select on your local network, and Mode 2 uses a UDP probe on the local network first and otherwise connects through an encrypted relay (the built-in MQTT-over-TLS relays, or your own relay when `VT_SYNC_RELAY` is set). Both transfers are end to end encrypted and stop when the sync window closes.
- **Secrets stay in memory.** Sync session IDs, invite tokens, key pairs and pairing data are generated per session, never written to the vault and wiped when a session ends.
- **Simple backups.** Use **Settings → Export ZIP** and **Import ZIP**, or copy the `vault` folder. Uninstalling the app leaves your journal folder in place.
- **Starting over.** **Settings → Delete all data** empties the `vault` folder (documents, screenshots, `.bak` copies and any scratch exports), writes a fresh empty journal and resets settings. The device identity used for sync is kept.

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
npm run source:archive   # release/Vault-Trade-Journal-2.3.6-source.tar.gz from git HEAD
npm run checksums        # release/SHA256SUMS.txt for the EXE, MSI, ZIP and desktop source archive (the published SHA256SUMS.txt also lists the mobile APK and mobile source archives)
npm run verify
node scripts/verify-release.mjs assets
node scripts/verify-release.mjs runtime
```

`source:archive` requires a clean git working tree, so the tarball always matches the tagged commit. Only the Windows x64 builds (EXE and MSI installers, portable ZIP) are published as release builds; the Electron code also compiles on macOS and Linux, but those builds are not part of this release.

**QR sync across networks**

QR invites work directly when both devices share a Wi-Fi network. For different networks (PC on a home router, phone on mobile data, or two different routers), the guest tries built-in MQTT-over-TLS relays (`broker.emqx.io` and `broker.hivemq.com`, port 8883) in parallel over IPv4. The QR invite carries the host's LAN addresses so the guest can try a direct local connection first; on Windows, allow Vault Trade Journal in Windows Firewall (Private and Public networks) so the phone can reach the PC on the same Wi-Fi. These brokers are public test services without an uptime or privacy guarantee; they only ever receive a random session topic and encrypted envelopes, never the invite token or vault data. If you prefer your own relay, run the small store-and-forward relay on a server behind HTTPS and point both desktop apps at it:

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
public/               Favicon and the bundled notification sound (public/sounds/notification.mp3)
build/                Application icon used by electron-builder
vault-trade-flutter/  Flutter mobile app for Android (same vault files and sync protocol)
licenses/             Third-party license texts
scripts/              Packaging, source archive, checksum, relay and verification scripts
docs/                 README screenshots and photos, the sync protocol document and the reminders spec
```

## Tech stack

Electron 33, React 18, TypeScript 5, Vite 6, lucide-react, jsQR and qrcode-generator, with no UI framework and no cloud backend. Data is stored atomically as JSON files on disk. Exported PDFs embed Roboto and Roboto Mono so every viewer draws the same characters. Notification sounds are a small bundled MP3 played by the renderer on desktop and by an Android raw resource on the phone. See [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md) for bundled components and licenses.

## License

**GPL-3.0-only** — see [LICENSE](LICENSE) for the full text and [NOTICE](NOTICE) for the project notice.

Vault Trade Journal is free software: you can redistribute it and/or modify it under the terms of the GNU General Public License as published by the Free Software Foundation, version 3 only. It is distributed in the hope that it will be useful, but **without any warranty**, even the implied warranty of merchantability or fitness for a particular purpose.

GPL-3.0 is a strong copyleft license. You may use, study, share and modify the app, including for commercial purposes. If you distribute the app or a modified version, you must keep it under GPL-3.0-only, provide the corresponding source code, and preserve the copyright and license notices. GPL does not forbid copying; it forbids distributing copies or derivatives under proprietary terms.

Third-party components keep their own licenses; see [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md) and [`licenses/`](licenses).

## Credits

Designed and built by **AS Works** ([github.com/asworks-dev](https://github.com/asworks-dev)). Made with Electron, React, Vite, lucide-react, jsQR, qrcode-generator, Roboto, Roboto Mono and Flutter. Vault Trade Journal is an independent project and is not affiliated with any broker, exchange or market-data provider.
