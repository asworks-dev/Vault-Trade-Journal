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
    <a href="https://github.com/asworks-dev/Vault-Trade-Journal/releases/tag/v3.1.9"><img src="https://img.shields.io/badge/release-3.1.9-0f766e?style=flat-square" alt="Release 3.1.9"></a>
    <img src="https://img.shields.io/badge/platform-Windows%20x64%20%C2%B7%20Android-334155?style=flat-square" alt="Platform: Windows x64 and Android">
  </p>

  <p>
    <a href="#download">Download</a> &nbsp;·&nbsp;
    <a href="#screenshots">Screenshots</a> &nbsp;·&nbsp;
    <a href="#desktop-app-in-detail">Desktop app</a> &nbsp;·&nbsp;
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
- **Saved symbols for fast entry, with easy removal.** Save the tickers you trade and pick them from a small chevron dropdown beside the Symbol field instead of typing them again for every trade. Hold a saved symbol to select several and remove them in one step — on both desktop and Android.
- **Free software.** Licensed under GPL-3.0-only, with full third-party notices.

## Screenshots

<p align="center"><sub>All photos show a fictional sample journal created for documentation. No personal or sample journal data is included in this repository, the installers or the source archive.</sub></p>

### Desktop app

<table>
  <tr>
    <td align="center" width="50%"><img src="docs/photos/trading-journal.png" alt="Trading Journal — every trade, in one calendar" width="100%"></td>
    <td align="center" width="50%"><img src="docs/photos/all-time-analysis.png" alt="All-Time Analysis — find out whether your edge is real" width="100%"></td>
  </tr>
  <tr>
    <td align="center" valign="top"><sub><strong>Trading Journal</strong> — click a week or month for its deep analysis, add a trade on any date, and watch win rate and profit factor update as you log.</sub></td>
    <td align="center" valign="top"><sub><strong>All-Time Analysis</strong> — expectancy per trade, max drawdown, recovery factor and the equity curve for all time or a rolling window.</sub></td>
  </tr>
</table>

<table>
  <tr>
    <td align="center" width="50%"><img src="docs/photos/consistency.png" alt="Consistency — see your streaks before they become habits" width="100%"></td>
    <td align="center" width="50%"><img src="docs/photos/playbook.png" alt="Playbook — write the rules before you trade" width="100%"></td>
  </tr>
  <tr>
    <td align="center" valign="top"><sub><strong>Consistency</strong> — the year view of every trading day, coloured by result, with a month view that jumps straight into the journal.</sub></td>
    <td align="center" valign="top"><sub><strong>Playbook &amp; Rules</strong> — thesis, strategy profile, pre-trade checklist, rule sections and reference screenshots, shareable as a PDF.</sub></td>
  </tr>
</table>

<table>
  <tr>
    <td align="center" width="50%"><img src="docs/photos/watchlist.png" alt="Watchlist — plan the setup before the market opens" width="100%"></td>
    <td align="center" width="50%"><img src="docs/photos/sync.png" alt="Encrypted sync — the same journal on every device" width="100%"></td>
  </tr>
  <tr>
    <td align="center" valign="top"><sub><strong>Watchlist</strong> — session, status, entry, stop, targets, triggers, notes and reminders for every setup you are stalking.</sub></td>
    <td align="center" valign="top"><sub><strong>Encrypted sync</strong> — a single-use five-minute QR invite or same-network pairing, with <strong>Include settings</strong> carrying theme, currency, the Watchlist toggle and saved symbols.</sub></td>
  </tr>
</table>

<table>
  <tr>
    <td align="center" width="50%"><img src="docs/photos/settings.png" alt="Settings — local-first by design" width="100%"></td>
  </tr>
  <tr>
    <td align="center" valign="top"><sub><strong>Settings</strong> — your data stays on your machine: plain JSON files, ZIP backup and restore, theme, display currency, reminders, Delete all data and license facts.</sub></td>
  </tr>
</table>

## Desktop app in detail

The Windows app is a single window with a left sidebar and a slim header. The sidebar carries the six pages in the order you use them — **Trading Journal**, **Playbook**, **All-Time Analysis**, **Watchlist** (when it is switched on in Settings), **Consistency** and **Settings** at the bottom. The header holds the **Sync** button (the QR icon: *Sync with a QR invite*) and the light/dark theme switch. Every page reads from the same local vault, so anything you change in one place — a result in the journal, a checked rule in the playbook, a reminder on a watchlist stock — is reflected everywhere else immediately and written to disk atomically.

### The Trading Journal

The Trading Journal is the home page and the heart of the app. It has three layers that stay in sync with each other:

- **The metrics strip.** Six numbers for the period you choose with the period dropdown: **Net P&L**, **win rate**, **profit factor**, **average win**, **average loss** and **total trades**. Switch between month, week, day and all time and the strip recalculates from the trades in that window.
- **The calendar.** A month grid where every trading day shows its net result, the number of trades logged that day and a compact `1W/1L` record badge. A **WEEK** column to the right shows each week's net result and win rate, and the bottom row closes with a month summary. Use the arrows to move between months.
- **The trade log.** Below the calendar, every trade for the selected day is listed as a card with its symbol, outcome tag (WIN, LOSS or BREAKEVEN), P&L, entry, stop, targets, RR and screenshot count. Click a card to expand it and see move percentage, captured percentage, shares, notes and screenshot thumbnails; open the full-screen gallery and step through images with the arrow keys. Edit or delete a trade from the same card.

Click a day to filter the log to that day, click a week cell or the month summary to open the **period deep analysis** (a focused report for that week or month), or press **Add trade** to open the trade ticket on the selected date. The session result at the top of the day drawer always shows the net for the day you are looking at, and you can export the day or a single trade as a PDF from the drawer's export menu. An empty journal opens with **"Your first trade starts here."** and a **Record your first trade** button that goes straight to the ticket.

### The trade ticket

The ticket is the form behind **Add trade**. It records:

- the **outcome** (WIN, LOSS or BREAKEVEN) and the signed **result** in your display currency;
- the **Symbol** (up to six letters on desktop) and an optional **percentage** of the move captured;
- **Entry price**, **stop loss** and **shares**, with the planned risk/reward derived automatically when you leave RR empty;
- the **take-profit ladder**: the first target is always shown and **Add target** adds more, up to ten. There is no separate exit price field — the highest take profit is the exit and drives the move, the planned R:R and the auto-calculated result. Old trades that only stored an exit price show it as their first take-profit target when edited;
- **entry and exit times**, a **notes** box and **screenshots** (PNG, JPEG or WebP, up to 8 MB each) added by file picker, drag-and-drop or paste.

The form validates as you type and refuses to save a trade without a symbol, a valid date or a usable price. Closing the ticket with the X, Escape or the backdrop auto-saves a valid draft and tells you so, while **Cancel** throws the draft away. Everything is long-only, matching the journal's model.

### Saved symbols — save, pick and remove

The small dropdown beside the **Symbol** field keeps the tickers you trade most, so you never retype them:

- **Save.** Type a ticker (1–6 letters on desktop), then press the small **Save** button under the Symbol field. The ticker is added to `savedSymbols` in `settings.json` (sorted A–Z, up to 60 symbols) and the button changes to **Saved** with a check. The hint beside it shows how many saved symbols are available for the current ticket.
- **Pick.** The dropdown trigger is icon-only — just a chevron (40 × 40 px) with no ticker text on it, exactly like the compact picker on the phone. Its tooltip and accessible label tell you how many are saved. Open it to see your saved tickers with a check on the current one; click one (or use the arrow keys and Enter) to put it in the Symbol field. The list shows all of your saved tickers with a check on the one already in the Symbol field, and the trigger is disabled when the list is empty.
- **Remove.** Open the dropdown and **click and hold** any saved symbol for about half a second. The menu does not pick the symbol — it switches into selection mode: each row gets a checkbox, the held symbol is checked, and a footer appears with **Cancel** and **Remove N**. Click more rows to tick them, then press **Remove N** to delete every checked ticker in one step. The menu closes, the ticket updates, the list is written to `settings.json` and a toast confirms what was removed. Keyboard users get the same flow: **Delete** or **Backspace** on a highlighted option starts selection, **Space** or **Enter** toggles rows, **Delete** confirms, **Escape** leaves selection mode.
- **Where the list lives.** Saved symbols are part of your settings, so they are included in the **ZIP backup/restore** and in **sync** when **Include settings** is on (see below). They are not tied to a single trade, and **Delete all data** clears them with the rest of your preferences.

### All-Time Analysis

All-Time Analysis reviews your full history or a rolling **12-month**, **90-day** or **30-day** window. The page is built from:

- **Twelve scorecard numbers:** net P&L, win rate, profit factor, average win, average loss, total trades, expectancy, max drawdown, recovery factor, best day, worst day and green days.
- **The equity curve** with its drawdown band underneath, so you can see when the account grew and how deep each pullback went.
- **The outcome mix** (win / loss / breakeven donut), **month-by-month** and **weekday** rhythm bars, current and best streaks, R-multiple buckets, a **symbol leaderboard** and written insight cards that call out what the numbers mean.
- **Export any range as a PDF** from the page header.

Hover a point on the equity curve to read the running balance and date. Every number is derived from the recorded trade results and entry/exit prices — nothing is entered twice.

### Consistency

Consistency turns your history into a full-year heat map. Every trading day is a square, coloured from light to deep green for a win, red for a loss or neutral for breakeven. The arrows browse previous and next years, so your history keeps working year after year. Month summaries show trading days, green days, red days, breakeven days and net P&L, and clicking a day opens its sheet with that day's trades and a direct link into the Trading Journal for that date. It is the fastest way to see whether a losing streak is one bad day or a pattern forming.

### Playbook & Rules

The Playbook is your strategy library. Each strategy is a sheet with:

- a **name** and a **thesis** (the reason the setup exists);
- **profile rows** — markets, timeframes, session, direction, max trades per day and risk per trade;
- a **pre-trade checklist** you tick before taking a setup;
- **seven rule sections** — entry, exit, risk, management, no-go, mindset and review — each with its own list of rules;
- **reference screenshots** with captions, attached the same way as trade screenshots.

Create, edit or delete strategies from the Playbook, move through them with the selector, and tick the checklist as a readiness bar before a trade. Any strategy can be shared as a **PDF** with the sheet and its rules, so the plan on your screen is the plan you review after the session.

### Watchlist and reminders

The Watchlist tracks the names you are stalking, trading or holding. The header shows a status summary strip (Planned, Watching, Entered, Exited, Passed), a search box, three dropdown filters (session, status and sort) and a **Share PDF** button that exports either the stocks currently shown or a single stock sheet.

Each stock card and its detail view keep the full plan: symbol, company name, **status**, **session** (pre-market, open, after-hours and so on), **bias**, **catalyst**, a **review date**, the price ladder (**entry**, **stop**, **target(s)** and **exit**), **triggers** with checkboxes you tick as they fire, timestamped **notes**, **screenshots** and a pin to keep important names at the top. Clicking a reminder time opens a date and time picker; the five reminder fields (on/off, date, time, note, fired status) are stored in `watchlist.json`.

**Watchlist reminders** are real Windows notifications. The desktop app checks the clock in its main process, keeps running in the notification-area tray when you close the window, and shows a native Windows toast even when the window is hidden. Every notification plays the app's own bundled sound (`notification.mp3`), including reminders, test alerts and incoming sync requests, and it follows Windows' media volume and mute settings. **Settings → Reminders & alerts → Test alert** checks the whole path. The full reminder specification is in [docs/reminders.md](docs/reminders.md), and the same reminder fields sync and back up to the phone.

### Encrypted sync and QR invites

Open **Sync** (the QR icon in the header) to start a transfer. Two modes share the same encrypted protocol (documented in [docs/sync-protocol.md](docs/sync-protocol.md)):

- **Same network.** The app finds other Vault Trade devices on your LAN, and pairing starts only when both sides select each other. The initiating device pushes its settings to the other side.
- **QR invite.** Show a single-use, five-minute invite that is drawn on screen immediately. The QR carries only the session, token, expiry, key fingerprint and this computer's LAN addresses — never trades or screenshots. Scan it with the in-app camera, a QR image or a pasted invite link. On the same Wi-Fi the guest connects straight to the LAN addresses in the invite; across different networks (a PC on one router and a phone on mobile data, or two phones on different providers) the guest falls back to built-in MQTT-over-TLS relays (EMQX and HiveMQ public test brokers) over IPv4, with encrypted envelopes only. For sensitive data you can point both devices at your own relay with `VT_SYNC_RELAY` and the bundled [`scripts/sync-relay.mjs`](scripts/sync-relay.mjs).

With **Include settings** switched on, the transfer also carries the settings document — **theme, display currency, the Watchlist toggle and saved symbols**. In a QR invite the host shares its settings with the guest; in same-network sync the initiating device pushes its settings. Device paths, sync keys and credentials never travel. During a QR transfer both devices show the same 6-character safety code to compare. Vault data travels end to end encrypted (ECDH P-256 key exchange, HKDF-SHA-256 derivation and AES-256-GCM envelopes), secrets live only in memory and are wiped when the session ends, and both devices merge rather than overwrite: new items are added, existing rows are kept, and reminder fields are filled in on the same stock on both sides. With **Include settings** off, no settings document is sent at all.

### Backup, restore and the ZIP archive

**Settings → Backup & restore** is the manual safety net:

- **Export ZIP** writes one archive with `manifest.json`, `journal.json`, `strategies.json`, `watchlist.json`, `settings.json` (including your `savedSymbols`) and a `screenshots/` folder with every attached image.
- **Import ZIP** reads a backup from this or another computer, adds every new trade, strategy and watchlist stock, keeps existing rows, fills in reminder fields on matching stocks, copies the screenshots into the vault and restores the archive's settings when it has them — theme, currency, the Watchlist toggle and saved symbols.
- **Load sample data** fills a sample December 2026 (every weekday, 46 trades), three strategies and six watchlist stocks with notes and three upcoming reminders, so you can explore every page before entering real trades.

You can also copy the `vault` folder itself to move everything by hand.

### Settings, themes, currency and Delete all data

**Settings** is organised in cards:

- **Appearance** — choose **Light** (the default, clean white and cobalt) or **Dark** (the obsidian terminal palette with electric turquoise accents). The header switch and these buttons both remember your choice.
- **Watchlist** — show or hide the Watchlist page in the sidebar.
- **Reminders & alerts** — send a **Test alert** to confirm Windows notifications and the app sound.
- **Display currency** — pick from 155 ISO 4217 currencies. Amounts are labelled with the currency symbol without converting them.
- **Local data vault** — see the vault folder path and open it in File Explorer.
- **Backup & restore** — Export ZIP, Import ZIP and Load sample data.
- **Start fresh** — **Delete all data** asks for confirmation and lists what will go, then deletes every trade, strategy, watchlist stock, reminder, screenshot, `.bak` copy and scratch export, cancels scheduled reminders and resets theme, currency, the Watchlist toggle and saved symbols. Any running sync is stopped first, and the action cannot be undone.
- **About** — the app version, runtime, scope, storage facts and license: **GPL-3.0-only**, open source on GitHub ([github.com/asworks-dev/Vault-Trade-Journal](https://github.com/asworks-dev/Vault-Trade-Journal)). There is no license card, license key or activation state anywhere in the app.

### Privacy, files and keyboard

The packaged renderer runs under a strict `default-src 'none'` Content Security Policy that allows only the app's own bundled files, local screenshot images and the bundled notification sound. A normal journal session makes no network requests; only an opt-in sync touches the network. All data lives in plain JSON files under `%APPDATA%\vault-trade-journal\vault\` (see [Your data](#your-data)). For keyboard and focus, every control has a visible focus ring, `Esc` closes drawers, menus and dialogs, motion respects your reduced-motion setting, and primary controls keep a 44 px minimum hit target.

## Mobile app (Android)

<p align="center">
  <img src="vault-trade-flutter/docs/photos/hero.png" alt="Vault Trade Journal for Android — five phones showing journal, analysis, consistency, playbook, watchlist and encrypted sync" width="100%">
</p>
<p align="center"><sub><strong>Vault Trade Journal for Android</strong> — the same journal, analysis, consistency map, playbook, watchlist and encrypted sync, built for the phone.</sub></p>

<table>
  <tr>
    <td align="center" width="50%"><img src="vault-trade-flutter/docs/photos/journal.png" alt="Journal — your trading month at a glance" width="100%"></td>
    <td align="center" width="50%"><img src="vault-trade-flutter/docs/photos/analysis.png" alt="Analysis — find your edge in the numbers" width="100%"></td>
  </tr>
  <tr>
    <td align="center" valign="top"><sub><strong>Journal</strong> — every trade in one calendar: daily results, win rate and profit factor at a glance.</sub></td>
    <td align="center" valign="top"><sub><strong>Analysis</strong> — cumulative P&amp;L, drawdown and expectancy across your history.</sub></td>
  </tr>
</table>

<table>
  <tr>
    <td align="center" width="50%"><img src="vault-trade-flutter/docs/photos/consistency.png" alt="Consistency — show up every day" width="100%"></td>
    <td align="center" width="50%"><img src="vault-trade-flutter/docs/photos/playbook.png" alt="Playbook — trade by your own rules" width="100%"></td>
  </tr>
  <tr>
    <td align="center" valign="top"><sub><strong>Consistency</strong> — how steadily you trade: a heat map of green and red days with your best streak</sub></td>
    <td align="center" valign="top"><sub><strong>Playbook</strong> — each strategy with its thesis, profile and pre-trade checklist.</sub></td>
  </tr>
</table>

<table>
  <tr>
    <td align="center" width="50%"><img src="vault-trade-flutter/docs/photos/watchlist.png" alt="Watchlist — plan before the open" width="100%"></td>
    <td align="center" width="50%"><img src="vault-trade-flutter/docs/photos/sync.png" alt="Sync — take your vault with you" width="100%"></td>
  </tr>
  <tr>
    <td align="center" valign="top"><sub><strong>Watchlist</strong> — entry, stop, targets, triggers and notes for every setup, with a reminder time you can tap to edit.</sub></td>
    <td align="center" valign="top"><sub><strong>Sync</strong> — pair devices by QR invite, end-to-end encrypted, with no account and no cloud.</sub></td>
  </tr>
</table>

The Flutter phone app lives in [`vault-trade-flutter/`](vault-trade-flutter) and uses the same vault files, the same settings and the same encrypted sync protocol as the desktop app. It is the journal-only edition: no broker connection, no account, no cloud and no telemetry, licensed under GPL-3.0-only. The phone UI uses the desktop palette and sharp clean style: white and cobalt blue in light mode, obsidian black and electric turquoise in dark mode (Ink · Obsidian), the real VT logo, Manrope UI text and JetBrains Mono numbers, a glass top bar with a settings gear and a floating glass island bottom nav with icon-only tabs that reveal the active tab name in the accent colour.

- **Android APK:** [Vault-Trade-Journal-Mobile-3.1.9.apk](https://github.com/asworks-dev/Vault-Trade-Journal/releases/download/v3.1.9/Vault-Trade-Journal-Mobile-3.1.9.apk)
- **Mobile source archive (tar.gz):** [Vault-Trade-Journal-Mobile-3.1.9-source.tar.gz](https://github.com/asworks-dev/Vault-Trade-Journal/releases/download/v3.1.9/Vault-Trade-Journal-Mobile-3.1.9-source.tar.gz)
- **Mobile source archive (ZIP for Windows):** [Vault-Trade-Journal-Mobile-3.1.9-source.zip](https://github.com/asworks-dev/Vault-Trade-Journal/releases/download/v3.1.9/Vault-Trade-Journal-Mobile-3.1.9-source.zip)
- **SHA-256 checksum:** [SHA256SUMS.txt](https://github.com/asworks-dev/Vault-Trade-Journal/releases/download/v3.1.9/SHA256SUMS.txt)
- **Source and build steps:** [`vault-trade-flutter/README.md`](vault-trade-flutter/README.md)

The APK is signed with the Flutter debug keystore. It installs on a phone but is not Play Store signed. Allow installs from this source on your phone when asked.

### Journal and the trade ticket

The phone Journal has the same structure as the desktop page: a period switch (Month, Week, Day, All time), the six metrics (Net P&L, win rate, profit factor, average win, average loss and trades), a month calendar with each day's result and a `1W/1L` record, a scrollable WEEK column with each week's net and win rate, a month summary and the trade log. Tap a date to filter that day and add a trade on it; tap a week cell or the month summary to open the deep analysis for that week or month. The day log lists that day's trades with their results and lets you open, edit or share one.

The ticket records a long-only trade with the take-profit ladder always visible from the first target, **Add target** for up to ten targets, auto R:R, result, entry and exit times, notes and screenshots. The first run opens on a friendly empty state that leads straight to a new trade, and every trade detail and day log can be shared as a desktop-style PDF.

### Saved symbols on the phone

Beside the Symbol field is the compact saved-symbols button, which shows the number of saved tickers and a chevron (or just the chevron when the list is empty). Type a ticker (up to 12 characters: letters, digits, `.` or `-`) and tap the small **Save** pill under the Symbol field; it changes to **Saved**, the ticker is stored in `settings.json` under `savedSymbols` (sorted A–Z, up to 60) and a toast confirms it.

Tap the saved-symbols button to open the **Saved symbols** sheet. Tap any row to put that ticker into the ticket, or **tap and hold** a row to manage the list: the sheet enters selection mode, the held symbol is already ticked with a checkbox, tapping other rows toggles them, and the footer shows an `N selected` counter with **Cancel** and **Remove N**. Pressing **Remove N** deletes every selected ticker from `settings.json`, updates the sheet in place, confirms the removal in the sheet hint and in a toast (`AAPL removed.` or `2 symbols removed.`), and closes the sheet if the list is now empty. The removal applies to the account on the phone and travels to the desktop through sync and ZIP backups like every other setting.

### Analysis and period deep dives

**Analysis** opens on All time with a 12-month, 90-day or 30-day window. Twelve scorecard numbers, insight cards, an equity curve with tap-to-inspect trades, the win/loss split, month, weekday and time-of-day bars, streaks, R-multiple buckets and symbol leaders all sit on one page, and the whole report shares as a PDF. **Week** and **month deep analyses** open from the Journal and add six KPIs, a cumulative P&L chart, a win/loss donut, day-by-day bars, risk/reward stats and a symbol breakdown.

### Consistency and Playbook

**Consistency** has a year map and a month map, summary stats (trading days, green days, red days, breakeven days, net P&L and best streak), a tappable day sheet that opens the journal for that date and PDF sharing. The **Playbook** holds your strategies: a selector, the thesis, profile rows, a pre-trade checklist, seven rule sections (entry, exit, risk, management, no-go, mindset and review) and reference screenshots, with PDF sharing for every strategy. Create, edit or delete strategies directly on the phone.

### Watchlist and phone reminders

The phone Watchlist has a status summary strip, upcoming reminders, search, three dropdown filters (session, status and sort), pinned stocks with inline session and status dropdowns, and a stock detail with the price ladder, thesis, triggers, notes, screenshots, reminder switch, reminder time and PDF sharing. Tap the reminder time, pick the date, pick the time and it is saved and rescheduled. Reminders arrive as local device notifications with the app's own sound, even when the app is closed or the phone is locked, and the five reminder fields sync and back up to the desktop app.

### Backup, sync and settings on the phone

**Settings** switches the Daylight and Obsidian themes, picks the display currency, toggles the Watchlist tab, sends a reminder test, opens the PDF exports, shows the local vault facts and **Delete all data** under Start fresh. **Backup** is one screen for **Export full vault** (a ZIP through the system save dialog, including trades, playbook, watchlist, reminders, screenshots and settings — theme, currency, Watchlist toggle and saved symbols), **Restore a backup** (system file picker, merges new rows and restores settings including saved symbols) and sample data.

**Sync** pairs nearby devices on the same Wi-Fi after both sides confirm, or shows a single-use five-minute **QR invite** that also works across different networks, with end-to-end encryption on every transfer. With **Include settings** on, theme, display currency, the Watchlist toggle and saved symbols travel with the vault; in a QR invite the host shares its settings with the guest, and in same-network sync the initiating device pushes them. Device paths, keys and credentials never travel.

## Download

Get the latest release from [github.com/asworks-dev/Vault-Trade-Journal/releases/latest](https://github.com/asworks-dev/Vault-Trade-Journal/releases/latest).

| Release asset | What it is |
| --- | --- |
| `Vault-Trade-Journal-Setup-2.3.7.exe` | **Windows installer (EXE).** Per-user setup for Windows 10/11 x64. No administrator rights needed, and uninstalling keeps your journal data. |
| `Vault-Trade-Journal-2.3.7-win-x64.msi` | **Windows Installer (MSI).** Guided per-user installation package for Windows 10/11 x64, with desktop and Start menu shortcuts. |
| `Vault-Trade-Journal-2.3.7-win-x64.zip` | **Portable build.** Extract it anywhere and run `Vault Trade Journal.exe`; nothing to install. |
| `Vault-Trade-Journal-2.3.7-source.tar.gz` | **Desktop source snapshot.** Clean `git archive` of tag `v3.1.9` (desktop app 2.3.7); no `node_modules`, build output, local data or development files. |
| `Vault-Trade-Journal-Mobile-3.1.9.apk` | **Android app (APK).** Flutter build 3.1.9 (version code 13) for Android phones. |
| `Vault-Trade-Journal-Mobile-3.1.9-source.tar.gz` | **Mobile source snapshot (tar.gz).** Clean `git archive` of `vault-trade-flutter/` at tag `v3.1.9`; unpack with `tar -xzf`. |
| `Vault-Trade-Journal-Mobile-3.1.9-source.zip` | **Mobile source snapshot (ZIP for Windows).** The same `vault-trade-flutter/` tree as the tarball, zipped for Windows Explorer. |
| `SHA256SUMS.txt` | **Checksums.** SHA-256 hashes for every file in the release, including the mobile app and both mobile source archives. |

**First launch**

1. Run the EXE or MSI installer, or extract the portable ZIP and run `Vault Trade Journal.exe`.
2. The journal opens empty with **“Your first trade starts here.”** Choose **Record your first trade** and the composer opens directly.
3. Add your first trade. The calendar, metrics, consistency map and all-time analysis fill in from there.

The Windows builds are not code-signed, so SmartScreen may ask you to confirm the first launch. To check a download, compare its hash with `SHA256SUMS.txt`:

```powershell
Get-FileHash .\Vault-Trade-Journal-Setup-2.3.7.exe -Algorithm SHA256
Get-FileHash .\Vault-Trade-Journal-2.3.7-win-x64.msi -Algorithm SHA256
```

## Features

- **Trading Journal.** A monthly calendar with daily P&L, weekly rollups, week analysis and a month deep-dive. Switch the metrics strip between month, week, day and all-time periods.
- **Performance metrics.** Net P&L, win rate, profit factor, average win, average loss and total trades, calculated from your recorded results.
- **Playbook & Rules.** Build a strategy library with a thesis, market profile, rule sections, a pre-trade checklist and reference screenshots. Create, edit, delete and share any strategy as a PDF.
- **All-Time Analysis.** Review your full history or a 12-month, 90-day or 30-day window with net P&L, expectancy, drawdown, recovery factor, best and worst day, equity curve, outcome mix, monthly and weekday rhythm, streaks, R-multiple buckets and a symbol leaderboard. Export any range as a PDF.
- **Watchlist.** Track stocks through Planned, Watching, Entered, Exited and Passed states with bias, session, catalyst, review date, entry/stop/take-profit/exit levels, triggers, notes and screenshots. Search, filter, sort, pin and export the list or a stock sheet as a PDF.
- **Saved symbols.** In the trade form on desktop and Android, type a ticker and press **Save** under the Symbol field to keep it. Next time open the chevron dropdown beside the Symbol field and click the symbol to fill it in. The list is stored in `settings.json` as `savedSymbols` (up to 60 symbols, sorted A–Z), shows **Saved** when the current ticker is already on the list, and travels through sync (with **Include settings** on) and ZIP backups with the other settings. The desktop trigger is icon-only, exactly like the phone. **To remove saved symbols**, open the dropdown and **click and hold** a symbol (desktop) or **tap and hold** a row in the Saved symbols sheet (Android): the list switches into selection mode with checkboxes, click or tap every ticker you want to delete and press **Remove N**. The desktop ticket accepts 1–6 letters; the phone accepts up to 12 characters (letters, digits, `.` or `-`).
- **Watchlist reminders.** Set a reminder on any stock with a local date, time and optional note. The desktop app checks the clock in its main process, keeps running in the notification-area tray when you close the window, and shows a native Windows notification even when the window is hidden; the phone app sends a local device notification at the set time even when the app is closed or the phone is locked. Both use the same five reminder fields, so a reminder set on one device syncs and backs up to the other. **Settings → Reminders & alerts → Test alert** checks desktop notifications; **Settings → Phone reminders** on the phone sends a test notification and opens the system notification settings when alerts are blocked. See [docs/reminders.md](docs/reminders.md).
- **Notification sound.** Every app notification on desktop and Android plays the app's own sound (`notification.mp3`). The Windows toast stays silent and the desktop renderer plays the bundled clip for reminders, test alerts and sync requests, also while the window sits in the tray. Android uses a dedicated notification channel with the bundled raw sound. Notification sounds follow the phone's and Windows' media volume and mute settings.
- **Quick reminder time edit (Android).** Tap the reminder time on a stock's detail screen, pick the date, pick the time and it is saved and rescheduled. The full **Edit reminder** screen is still there for the note and the other fields.
- **Consistency map.** A full-year activity heat map with previous and next year browsing, so your history keeps working year after year.
- **Trade composer.** Record the signed result, symbol, entry price, stop loss, shares, percentage of the move captured, up to ten take-profit targets, entry and exit times and notes. The first take-profit field is always shown (desktop and Android), **Add target** adds more, and the highest target is the exit price — there is no separate exit price field. Leave risk/reward empty and it is calculated from entry, stop loss and the highest target. Old trades saved with only an exit price keep that price as their first take-profit target when edited. The journal uses a long-only trade model.
- **Screenshots.** Attach multiple screenshots to a trade or reference image by file picker, drag and drop or paste (PNG, JPEG or WebP, up to 8 MB each). Open the full-screen gallery and move through images with the arrow keys.
- **Backup & restore.** Use **Settings → Export ZIP** to save trades, strategies, watchlist items (including their reminder fields), settings (including saved symbols) and screenshots in one archive, and **Import ZIP** to bring them to another machine — the archive's settings, including saved symbols, are restored on import. On the phone app, **Backup → Export full vault** opens the system save dialog so you choose the folder (for example Downloads or a Documents folder) and the ZIP is written there; **Restore a backup** opens the system file picker. Importing adds new items, keeps existing rows, and merges reminder fields on a stock that exists on both sides. **Settings → Backup & restore → Load sample data** fills a sample December 2026 (every weekday, 46 trades), three strategies and six watchlist stocks with notes and three upcoming reminders.
- **Delete all data.** In **Settings → Start fresh → Delete all data** (desktop and Android) you can wipe everything and begin again: after a confirmation that lists what will go, the app removes every trade, strategy, watchlist stock, reminder, attached screenshot, exported copy and backup scratch file, cancels scheduled reminders and resets the theme, display currency, watchlist preference and saved symbols to their defaults. The journal opens empty again. Any running sync is stopped first, and the action cannot be undone — export a ZIP backup first if you may want your history later.
- **Sync & QR invites.** Open **Sync** to find Vault Trade devices on the same network and pair only when both sides select each other. Open **QR invite** to show a single-use, five-minute invite (only the session, token, expiry, key fingerprint and this computer's LAN addresses) immediately, or scan one with the in-app camera, a QR image, or paste its link. On the desktop host, **Copy invite link** copies the link and the guest has a paste field, so pairing does not depend on a camera. QR sync works on the same Wi-Fi **and across different networks** (a PC on one router and a phone on mobile data, or two phones on different providers): on the same network the guest connects straight to the LAN addresses in the QR (older invites fall back to a UDP probe on port 47823), and across networks — or when the local network is blocked — the guest tries built-in MQTT-over-TLS relays (EMQX and HiveMQ public test brokers) in parallel over IPv4, with a hard 6-second round timeout and up to 24 seconds of retries. The relays only see a random session topic and end-to-end encrypted envelopes; the invite token and vault data never leave the two devices in readable form. A newer invite with extra fields still pairs with an older app because unknown fields are ignored. **Include settings** on the sync screen decides whether theme, display currency, the Watchlist toggle and saved symbols travel with the vault; in a QR invite the host shares its settings, in same-network sync the initiating device pushes them. During a QR transfer both devices show the same 6-character safety code to compare; Same-Network sync does not show it because both sides already confirm the device. These public brokers are best-effort test services with no uptime guarantee, so for sensitive data use your own relay (see below). When a phone scans a phone invite with its system camera (`vaulttrade://pair`), the app opens its Sync approval screen, and when a phone approves a desktop invite the desktop app brings its sync window forward with a system notification. Vault data travels end to end encrypted (ECDH P-256, HKDF-SHA-256, AES-256-GCM); the QR code contains only the invite, never trades or screenshots. Secrets are wiped on completion, cancellation or expiry. The full protocol is in [docs/sync-protocol.md](docs/sync-protocol.md).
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
    ├── settings.json      theme, display currency, Watchlist toggle and saved symbols
    └── screenshots\       images attached to trades and references
```

- **Nothing leaves your machine unless you start a sync or export.** There is no account, database, telemetry or activation record.
- **No key to recover.** There is no license file or activation state; the app runs and reinstalls without a key.
- **No background network activity.** A normal journal session makes no network requests. The packaged renderer runs under a strict `default-src 'none'` Content Security Policy (it allows only the app's own bundled files, local screenshot images and the bundled notification sound). Sync is opt-in: Mode 1 talks directly to the device you select on your local network, and Mode 2 uses a UDP probe on the local network first and otherwise connects through an encrypted relay (the built-in MQTT-over-TLS relays, or your own relay when `VT_SYNC_RELAY` is set). Both transfers are end to end encrypted and stop when the sync window closes.
- **Secrets stay in memory.** Sync session IDs, invite tokens, key pairs and pairing data are generated per session, never written to the vault and wiped when a session ends.
- **Simple backups.** Use **Settings → Export ZIP** and **Import ZIP**, or copy the `vault` folder. Uninstalling the app leaves your journal folder in place.
- **Starting over.** **Settings → Delete all data** empties the `vault` folder (documents, screenshots, `.bak` copies and any scratch exports), writes a fresh empty journal and resets settings. The device identity used for sync is kept.

## Build from source

**Requirements:** Node.js 22.12 or newer (Electron 45 needs it), npm 10 or newer, and Windows 10/11 x64 for the Windows release build. The release was verified with Node.js 24 and npm 11.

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
npm run source:archive   # release/Vault-Trade-Journal-2.3.7-source.tar.gz from git HEAD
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
docs/                 README photos, the sync protocol document and the reminders specs
```

## Tech stack

Electron 45, React 18, TypeScript 5, Vite 6, lucide-react, jsQR and qrcode-generator, with no UI framework and no cloud backend. Data is stored atomically as JSON files on disk. Exported PDFs embed Roboto and Roboto Mono so every viewer draws the same characters. Notification sounds are a small bundled MP3 played by the renderer on desktop and by an Android raw resource on the phone. See [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md) for bundled components and licenses.

## License

**GPL-3.0-only** — see [LICENSE](LICENSE) for the full text and [NOTICE](NOTICE) for the project notice.

Vault Trade Journal is free software: you can redistribute it and/or modify it under the terms of the GNU General Public License as published by the Free Software Foundation, version 3 only. It is distributed in the hope that it will be useful, but **without any warranty**, even the implied warranty of merchantability or fitness for a particular purpose.

GPL-3.0 is a strong copyleft license. You may use, study, share and modify the app, including for commercial purposes. If you distribute the app or a modified version, you must keep it under GPL-3.0-only, provide the corresponding source code, and preserve the copyright and license notices. GPL does not forbid copying; it forbids distributing copies or derivatives under proprietary terms.

Third-party components keep their own licenses; see [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md) and [`licenses/`](licenses).

## Credits

Designed and built by **AS Works** ([github.com/asworks-dev](https://github.com/asworks-dev)). Made with Electron, React, Vite, lucide-react, jsQR, qrcode-generator, Roboto, Roboto Mono and Flutter. Vault Trade Journal is an independent project and is not affiliated with any broker, exchange or market-data provider.

Copyright (C) 2026 AS Works. "Vault Trade Journal", "Vault Trade" and the VT monogram identify this project; modified versions should use a different name and logo.
