<p align="center">
  <img src="docs/photos/hero.png" alt="Vault Trade Journal for Android — five phones showing journal, analysis, consistency, playbook, watchlist and encrypted sync" width="100%">
</p>

<div align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/monogram_dark.png">
    <img src="assets/monogram_light.png" alt="Vault Trade" width="104">
  </picture>

  <h1>Vault Trade Journal — mobile (Flutter)</h1>

  <p><strong>The local-first trading journal for Android. Same vault files, same encrypted sync, no account.</strong></p>

  <p>
    <a href="../LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0--only-2f855a?style=flat-square" alt="License: GPL-3.0-only"></a>
    <a href="https://github.com/asworks-dev/Vault-Trade-Journal/releases/tag/v3.1.8"><img src="https://img.shields.io/badge/release-3.1.8-0f766e?style=flat-square" alt="Release 3.1.8"></a>
    <img src="https://img.shields.io/badge/version-3.1.8%2B12-334155?style=flat-square" alt="Version 3.1.8+12">
    <img src="https://img.shields.io/badge/platform-Android-334155?style=flat-square" alt="Platform: Android">
  </p>

  <p>
    <a href="#download">Download</a> &nbsp;·&nbsp;
    <a href="#screenshots">Screenshots</a> &nbsp;·&nbsp;
    <a href="#pages-and-features">Pages and features</a> &nbsp;·&nbsp;
    <a href="#vault-data">Vault data</a> &nbsp;·&nbsp;
    <a href="#run-test-and-build">Build</a> &nbsp;·&nbsp;
    <a href="#license">License</a>
  </p>
</div>

A local-first trading journal for phones, built alongside the Vault Trade Journal
desktop app **2.3.7**. It uses the same vault files and the same encrypted sync
protocol as desktop. The phone UI uses the desktop palette and sharp clean
style: white and cobalt blue in light mode, obsidian black and electric
turquoise in dark mode (Ink · Obsidian), the real VT logo, Manrope UI text and
JetBrains Mono numbers, a glass top bar with a settings gear and a floating
glass island bottom nav with icon-only tabs that reveal the active tab name in
the accent colour. The launcher icon and splash use the VT monogram on
obsidian. **Version 3.1.8+12** (version code 12).

No account, no cloud, no tracking. AS Works, GPL-3.0-only.

## Download

- **Android APK:** [Vault-Trade-Journal-Mobile-3.1.8.apk](https://github.com/asworks-dev/Vault-Trade-Journal/releases/download/v3.1.8/Vault-Trade-Journal-Mobile-3.1.8.apk)
- **Mobile source archive (tar.gz):** [Vault-Trade-Journal-Mobile-3.1.8-source.tar.gz](https://github.com/asworks-dev/Vault-Trade-Journal/releases/download/v3.1.8/Vault-Trade-Journal-Mobile-3.1.8-source.tar.gz)
- **Mobile source archive (ZIP for Windows):** [Vault-Trade-Journal-Mobile-3.1.8-source.zip](https://github.com/asworks-dev/Vault-Trade-Journal/releases/download/v3.1.8/Vault-Trade-Journal-Mobile-3.1.8-source.zip)
- **SHA-256 checksum:** [SHA256SUMS.txt](https://github.com/asworks-dev/Vault-Trade-Journal/releases/download/v3.1.8/SHA256SUMS.txt)
- **Desktop app (Windows):** [Vault Trade Journal 3.1.8 release](https://github.com/asworks-dev/Vault-Trade-Journal/releases/tag/v3.1.8) · [root README](../README.md)
- **All releases:** [Releases](https://github.com/asworks-dev/Vault-Trade-Journal/releases)

The APK is signed with the Flutter debug keystore. It installs on a phone but is
not Play Store signed. Allow installs from this source on your phone when asked.

## Screenshots

All photos show a fictional sample journal created for documentation. No personal or sample journal data is included in this repository.

<p align="center">
  <img src="docs/photos/hero.png" alt="Vault Trade Journal for Android — five phones showing journal, analysis, consistency, playbook, watchlist and encrypted sync" width="100%">
</p>
<p align="center"><sub><strong>Vault Trade Journal for Android</strong> — journal, analysis, consistency, playbook, watchlist and encrypted sync on the phone.</sub></p>

<table>
  <tr>
    <td align="center" width="50%"><img src="docs/photos/journal.png" alt="Journal — every trade, one calendar" width="100%"></td>
    <td align="center" width="50%"><img src="docs/photos/analysis.png" alt="Analysis — find where your edge is" width="100%"></td>
  </tr>
  <tr>
    <td align="center" valign="top"><sub><strong>Journal</strong> — every trade in one calendar: daily results, win rate and profit factor at a glance.</sub></td>
    <td align="center" valign="top"><sub><strong>Analysis</strong> — cumulative P&amp;L, drawdown and expectancy across your history.</sub></td>
  </tr>
</table>

<table>
  <tr>
    <td align="center" width="50%"><img src="docs/photos/consistency.png" alt="Consistency — show up every day" width="100%"></td>
    <td align="center" width="50%"><img src="docs/photos/playbook.png" alt="Playbook — trade by your own rules" width="100%"></td>
  </tr>
  <tr>
    <td align="center" valign="top"><sub><strong>Consistency</strong> — how steadily you trade: a heat map of green and red days with your best streak.</sub></td>
    <td align="center" valign="top"><sub><strong>Playbook</strong> — each strategy with its thesis, profile and pre-trade checklist.</sub></td>
  </tr>
</table>

<table>
  <tr>
    <td align="center" width="50%"><img src="docs/photos/watchlist.png" alt="Watchlist — plan before the open" width="100%"></td>
    <td align="center" width="50%"><img src="docs/photos/sync.png" alt="Sync — take your vault with you" width="100%"></td>
  </tr>
  <tr>
    <td align="center" valign="top"><sub><strong>Watchlist</strong> — entry, stop, targets, triggers and notes for every setup, with a reminder time you can tap to edit.</sub></td>
    <td align="center" valign="top"><sub><strong>Sync</strong> — pair devices by QR invite, end-to-end encrypted, with no account and no cloud.</sub></td>
  </tr>
</table>

## Pages and features

### Journal and the trade ticket

The Journal has the same structure as the desktop page: a period switch (Month, Week, Day, All time), the six metrics (Net P&L, win rate, profit factor, average win, average loss and trades), a month calendar with each day's result and a `1W/1L` record, a scrollable WEEK column with each week's net and win rate, a month summary and the trade log. Tap a date to filter that day and add a trade on it; tap a week cell or the month summary to open the deep analysis for that week or month. The day log lists that day's trades with their results and lets you open, edit or share one as a PDF.

The ticket records a long-only trade with the take-profit ladder always visible from the first target, **Add target** for up to ten targets, auto R:R, result, entry and exit times, notes and up to twelve screenshots. There is no separate exit price field: the highest take profit is the exit and drives the move, the planned R:R and the auto-calculated result. Old trades that only stored an exit price show it as their first take-profit target when edited. Closing a dirty ticket keeps a valid draft instead of losing your work. The first run opens on a friendly empty state that leads straight to a new trade.

### Saved symbols

Beside the Symbol field is the compact saved-symbols button, which shows the number of saved tickers and a chevron (or just the chevron when the list is empty). Type a ticker (up to 12 characters: letters, digits, `.` or `-`) and tap the small **Save** pill under the Symbol field; it changes to **Saved** with a check, the ticker is stored in `settings.json` under `savedSymbols` (sorted A–Z, up to 60) and a toast confirms it.

Tap the saved-symbols button to open the **Saved symbols** sheet. Tap any row to put that ticker into the ticket, or **tap and hold** a row to manage the list: the sheet switches into selection mode, the held symbol is already ticked with a checkbox, tapping other rows toggles them, and the footer shows an `N selected` counter with **Cancel** and **Remove N**. Pressing **Remove N** deletes every selected ticker from `settings.json`, updates the sheet in place, confirms the removal in the sheet hint and in a toast (`AAPL removed.` or `2 symbols removed.`), and closes the sheet when no saved symbols remain. Removing a symbol does not touch existing trades; the updated list travels to the desktop through sync (with **Include settings** on) and ZIP backups like every other setting. **Delete all data** clears the whole list.

### Analysis

Analysis opens on All time with a 12-month, 90-day or 30-day window. Twelve scorecard numbers (net P&L, win rate, profit factor, average win and average loss, total trades, expectancy, max drawdown, recovery factor, best day, worst day and green days), insight cards, an equity curve with tap-to-inspect trades, the win/loss split, month, weekday and time-of-day bars, streaks, R-multiple buckets and symbol leaders all sit on one page, and the whole report shares as a PDF. Week and month deep analyses open from the Journal and add six KPIs, a cumulative P&L chart, a win/loss donut, day-by-day bars, risk/reward stats and a symbol breakdown.

### Consistency and Playbook

Consistency has a year map and a month map, summary stats (trading days, green days, red days, breakeven days, net P&L and best streak), a tappable day sheet that opens the journal for that date and PDF sharing. The Playbook holds your strategies: a selector, the thesis, profile rows, a pre-trade checklist, seven rule sections (entry, exit, risk, management, no-go, mindset and review) and reference screenshots, with PDF sharing for every strategy. Create, edit or delete strategies directly on the phone.

### Watchlist and phone reminders

The Watchlist has a status summary strip, upcoming reminders, search, three dropdown filters (session, status and sort), pinned stocks with inline session and status dropdowns, and a stock detail with the price ladder (entry, stop, targets and exit), thesis, triggers with checkboxes, notes, screenshots, reminder switch, reminder time and PDF sharing. Tap the reminder time, pick the date, pick the time and it is saved and rescheduled; the full **Edit reminder** screen is still there for the note and the other fields.

Reminders arrive as local device notifications with the app's own sound (`res/raw/notification.mp3` on a dedicated notification channel), even when the app is closed or the phone is locked. The five reminder fields (on/off, date, time, note, fired status) sync and back up to the desktop app, so a reminder set on either device reaches the other.

### Backup, sync and settings

**Backup** is one screen for **Export full vault**, **Restore a backup** and sample data. Export writes a full vault ZIP (`manifest.json`, the four JSON documents and every screenshot) through the system save dialog (`ACTION_CREATE_DOCUMENT` on Android) so you choose the folder and the ZIP is saved there as a normal file in Files; cancelling the dialog leaves everything unchanged. Restore opens the file picker: import merges missing rows while existing local rows win, a watchlist stock that exists on both sides merges its reminder fields, and the archive's settings — theme, display currency, Watchlist toggle and saved symbols — are restored when the archive has `settings.json`. Legacy journal ZIP and plain `journal.json` import are also accepted.

**Sync** uses the same wire protocol and `vaulttrade://pair` QR invite as desktop: P-256 ECDH, HKDF, AES-256-GCM, token proof, sequence checks, manifest diff and merge. Nearby LAN mode uses UDP discovery on port 47823 and HTTP on the LAN; the two devices pair after both sides confirm. QR host/guest mode shows a short single-use invite (`sid`, `tok`, `exp`, `fp`; about 145 characters) immediately, and the host starts the built-in relays in the background. Scanning a phone QR with another phone uses the system camera (`vaulttrade://pair`); on desktop you can paste the link copied with **Copy invite link**. QR sync works on the same Wi-Fi and across different networks (for example home Wi-Fi to mobile data): on the same network the guest connects to the host's LAN addresses in the QR (older invites fall back to the UDP probe on port 47823), and across networks it connects through the built-in MQTT-over-TLS relays (EMQX and HiveMQ public test brokers, port 8883), each bounded by a hard 6-second timeout that covers TCP, TLS and MQTT. Relays see only a random session topic and end-to-end encrypted envelopes; public test brokers have no uptime guarantee, and a self-hosted relay can be set at build time with `--dart-define=VT_SYNC_RELAY=...` (it is tried before the built-in relays).

With **Include settings** on, theme, display currency, the Watchlist toggle and saved symbols travel with the vault. In a QR invite the host shares its settings with the guest; in same-network sync the initiating device pushes its settings. Device paths, sync keys and credentials never travel. During a QR transfer both devices show the same 6-character safety code; Same-Network mode does not show it because both sides already confirm the device. A newer invite with extra query fields still pairs with an older app because unknown fields are ignored. The QR camera screen has close and torch buttons on dark circles, and a desktop invite approved on the phone brings the desktop sync window forward with a notification.

**Settings** switches the Daylight/Obsidian theme, picks the display currency (155 ISO 4217 currencies, from US Dollar and Euro to Albanian Lek ALL, with search and labels only — no conversion), toggles the Watchlist tab, sends a reminder test, opens the full vault backup, opens the PDF exports, shows the local vault facts and **Delete all data** under Start fresh, and lists license and notices facts. **Delete all data** asks first, then removes every trade, strategy, watchlist stock, reminder, screenshot and the device's scheduled notifications, cancels any running sync, resets the theme, display currency, watchlist visibility and saved symbols to their defaults, and leaves an empty journal. The device identity file (`.device.json`) is kept so sync still recognises this phone. The action cannot be undone; export a backup first if you may want your history later.

## Vault data

On a phone the vault lives in the app documents folder:

```text
vault/
  journal.json       trades (desktop-compatible)
  strategies.json    playbook (desktop-compatible)
  watchlist.json     stocks and reminder fields (desktop-compatible)
  settings.json      theme, currency, watchlist flag and saved symbols (desktop-compatible)
  .device.json       local device id and name (never synced, kept by Delete all data)
  screenshots/       PNG / JPEG / WebP attachments (max 8 MB each)
```

**Delete all data** removes every other file and folder in `vault/`, empties `screenshots/` and writes fresh empty `journal.json`, `strategies.json`, `watchlist.json` and default `settings.json` (including an empty `savedSymbols`).

The browser preview stores the same documents in `localStorage` (`vault.journal`, `vault.strategies`, `vault.watchlist`, `vault.settings`). The app opens empty on first run. Demo data is never seeded by the app; it is used only by the preview test helper (`tools/seed-demo.mjs`).

## Project layout

```text
lib/
  main.dart, app.dart, app_info.dart
  theme/                  design tokens, light and dark palettes, type
  models/                 vault models
  logic/                  defaults, normalizers, R:R, metrics, analysis,
                          calendar, reminders, PDF reports, backup transfer,
                          sync crypto, sync protocol, sync URI, desktop compat
  data/                   controller and native / web vault backends
  services/               local notification service, deep links, system insets
  widgets/                buttons, fields, sheets, cards, charts, toast
  screens/                splash, shell, journal, ticket form/detail,
                          period analysis, all-time analysis, consistency,
                          playbook, watchlist, stock detail/editor, settings,
                          sync, QR scanner
android/app/src/main/res/
  raw/notification.mp3    bundled notification sound (raw resource)
  raw/keep.xml            keeps the sound in release builds (resource shrinking)
  drawable/ic_stat_vt.png notification status-bar icon
test/                     logic, sync, compatibility and widget tests
tools/
  serve-web.mjs           static server for build/web
  seed-demo.mjs           preview-only demo vault
  verify-preview.mjs      phone-viewport end-to-end preview check
docs/
  reminders-mobile.md     reminder design, limits and phone test steps
  photos/                 curated README photos
licenses/                 SIL OFL 1.1 texts for the three bundled fonts
assets/                   monogram, app icon, bundled fonts
```

## Run, test and build

```bash
flutter pub get
flutter analyze
flutter test
flutter test test/compat_test.dart
flutter run                         # phone or emulator
flutter build apk --debug           # debug APK for device testing
flutter build apk --release         # release APK
flutter build web --release         # browser preview build
```

Preview in a desktop browser at phone size:

```bash
flutter build web --release
node tools/serve-web.mjs build/web 4180
# open http://127.0.0.1:4180/
```

`node tools/verify-preview.mjs` serves `build/web` on a local port, drives it with the `agent-browser` CLI at 390×844, records a trade, seeds the demo vault, walks every page (including sync pages), checks text and browser errors, and writes screenshots to `build/preview-shots/`.

## Platform notes and limits

- **Android** — label "Vault Trade Journal", `compileSdk = 37`, core library desugaring. Permissions: internet, network/Wi-Fi state, multicast, camera, notifications, boot completed, exact alarm, vibrate. Notification receivers are registered for scheduled and post-boot delivery. The notification icon is the drawable `ic_stat_vt` (kept in release builds by a manifest reference), the reminder sound is `res/raw/notification.mp3` used by the `watchlist_reminders_v2` channel, and the app receives `vaulttrade://pair` links. The channel is created on first reminder; changing the sound on a phone that already installed an older build needs the new channel id because Android channels cannot be edited after creation.
- **iOS** — `Info.plist` includes camera and local-network usage text. Building and running on iOS was not tested here (Windows host). iOS uses the system notification sound.
- **Web preview** — cannot schedule OS notifications, open the camera, run LAN sockets or QR hosting. Those controls explain the limit. Backup export downloads a ZIP; import and photo picking show a message in preview.
- **Not verified on hardware here** — real notification delivery and the custom sound on a physical Android phone, camera QR scan and scanner overlay, the system save dialog for ZIP export, cross-network QR sync between two devices, the `vaulttrade://pair` link, LAN sync between two devices, iOS build. See [`docs/reminders-mobile.md`](docs/reminders-mobile.md).

## License

GPL-3.0-only. See `LICENSE`, `NOTICE` and `THIRD-PARTY-NOTICES.md`. Bundled font licenses are in `licenses/`, and the open-source package license page is available in the app under Settings.
