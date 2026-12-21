# Vault Trade Journal — mobile (Flutter)

A local-first trading journal for phones, built alongside the Vault Trade Journal
desktop app **2.3.5**. It uses the same vault files and the same encrypted sync
protocol as desktop. The phone UI uses the desktop palette and sharp clean
style: white and cobalt blue in light mode, obsidian black and electric
turquoise in dark mode (Ink · Obsidian), the real VT logo, Manrope UI text and
JetBrains Mono numbers, a glass top bar with a settings gear and a floating
glass island bottom nav with icon-only tabs that reveal the active tab name in
the accent colour. The launcher icon and splash use the VT monogram on
obsidian. **Version 3.1.5+9** (version code 9).

No account, no cloud, no tracking. AS Works, GPL-3.0-only.

<p align="center">
  <img src="docs/photos/hero.png" alt="Vault Trade Journal for Android — five phones showing journal, analysis, playbook, watchlist and encrypted sync" width="100%">
</p>

## Download

- **Android APK:** [Vault-Trade-Journal-Mobile-3.1.5.apk](https://github.com/asworks-dev/Vault-Trade-Journal/releases/download/v3.1.5/Vault-Trade-Journal-Mobile-3.1.5.apk) (85 MB)
- **Mobile source archive (tar.gz):** [Vault-Trade-Journal-Mobile-3.1.5-source.tar.gz](https://github.com/asworks-dev/Vault-Trade-Journal/releases/download/v3.1.5/Vault-Trade-Journal-Mobile-3.1.5-source.tar.gz)
- **Mobile source archive (ZIP for Windows):** [Vault-Trade-Journal-Mobile-3.1.5-source.zip](https://github.com/asworks-dev/Vault-Trade-Journal/releases/download/v3.1.5/Vault-Trade-Journal-Mobile-3.1.5-source.zip)
- **SHA-256 checksum:** [SHA256SUMS.txt](https://github.com/asworks-dev/Vault-Trade-Journal/releases/download/v3.1.5/SHA256SUMS.txt)
- **Desktop app (Windows):** [Vault Trade Journal 3.1.5 release](https://github.com/asworks-dev/Vault-Trade-Journal/releases/tag/v3.1.5) · [root README](../README.md)
- **All releases:** [Releases](https://github.com/asworks-dev/Vault-Trade-Journal/releases)

The APK is signed with the Flutter debug keystore. It installs on a phone but is
not Play Store signed. Allow installs from this source on your phone when asked.

## Screenshots

<p align="center">
  <img src="docs/photos/journal.png" alt="Journal — your trading month at a glance" width="49%">
  <img src="docs/photos/analysis.png" alt="Analysis — find your edge in the numbers" width="49%">
</p>
<p align="center">
  <img src="docs/photos/consistency.png" alt="Consistency — show up every day" width="49%">
  <img src="docs/photos/playbook.png" alt="Playbook — trade by your own rules" width="49%">
</p>
<p align="center">
  <img src="docs/photos/watchlist.png" alt="Watchlist — plan before the open" width="49%">
  <img src="docs/photos/sync.png" alt="Sync — take your vault with you" width="49%">
</p>

All screenshots show a fictional sample journal created for documentation.

<table>
  <tr>
    <td align="center"><img src="docs/photos/01-journal-empty.png" alt="Empty journal with the first-trade prompt" width="100%"></td>
    <td align="center"><img src="docs/photos/04-journal-calendar.png" alt="Journal calendar with day results, week column and month metrics" width="100%"></td>
    <td align="center"><img src="docs/photos/05-journal-day-log.png" alt="Journal filtered to one day with the trade log" width="100%"></td>
    <td align="center"><img src="docs/photos/23-journal-obsidian.png" alt="Journal in the obsidian dark theme" width="100%"></td>
  </tr>
  <tr>
    <td align="center"><sub>Empty journal</sub></td>
    <td align="center"><sub>Journal calendar</sub></td>
    <td align="center"><sub>Day log</sub></td>
    <td align="center"><sub>Obsidian dark journal</sub></td>
  </tr>
</table>

<table>
  <tr>
    <td align="center"><img src="docs/photos/03-trade-detail.png" alt="Trade ticket detail with execution levels, risk, reward and edit actions" width="100%"></td>
    <td align="center"><img src="docs/photos/06-week-analysis.png" alt="Week deep analysis with KPIs, P&amp;L chart, win/loss donut and day bars" width="100%"></td>
    <td align="center"><img src="docs/photos/07-month-analysis.png" alt="Month deep analysis with KPIs, equity chart and symbol breakdown" width="100%"></td>
    <td align="center"><img src="docs/photos/11-analysis.png" alt="All-time analysis with scorecard, equity curve and drawdown" width="100%"></td>
  </tr>
  <tr>
    <td align="center"><sub>Trade ticket</sub></td>
    <td align="center"><sub>Week deep analysis</sub></td>
    <td align="center"><sub>Month deep analysis</sub></td>
    <td align="center"><sub>All-time analysis</sub></td>
  </tr>
</table>

<table>
  <tr>
    <td align="center"><img src="docs/photos/12-analysis-edge.png" alt="Analysis edge cards and symbol leaders" width="100%"></td>
    <td align="center"><img src="docs/photos/13-consistency-year.png" alt="Consistency year heat map" width="100%"></td>
    <td align="center"><img src="docs/photos/14-consistency-month.png" alt="Consistency month view with summary stats" width="100%"></td>
    <td align="center"><img src="docs/photos/08-playbook.png" alt="Playbook strategy ledger" width="100%"></td>
  </tr>
  <tr>
    <td align="center"><sub>Analysis edge</sub></td>
    <td align="center"><sub>Consistency · year</sub></td>
    <td align="center"><sub>Consistency · month</sub></td>
    <td align="center"><sub>Playbook</sub></td>
  </tr>
</table>

<table>
  <tr>
    <td align="center"><img src="docs/photos/09-playbook-ledger.png" alt="Playbook rule ledger with strategy sections" width="100%"></td>
    <td align="center"><img src="docs/photos/10-playbook-editor.png" alt="Playbook strategy editor with checklist and rule sections" width="100%"></td>
    <td align="center"><img src="docs/photos/15-watchlist.png" alt="Watchlist with status summary strip, filters and stock cards" width="100%"></td>
    <td align="center"><img src="docs/photos/16-watch-detail.png" alt="Stock detail with setup ladder, thesis, triggers and notes" width="100%"></td>
  </tr>
  <tr>
    <td align="center"><sub>Playbook rules</sub></td>
    <td align="center"><sub>Strategy editor</sub></td>
    <td align="center"><sub>Watchlist</sub></td>
    <td align="center"><sub>Stock detail</sub></td>
  </tr>
</table>

<table>
  <tr>
    <td align="center"><img src="docs/photos/17-watch-reminder.png" alt="Edit stock screen with price ladder, thesis and triggers" width="100%"></td>
    <td align="center"><img src="docs/photos/18-settings.png" alt="Settings with appearance, preferences and backup actions" width="100%"></td>
    <td align="center"><img src="docs/photos/19-settings-vault.png" alt="Settings vault facts and start fresh section" width="100%"></td>
    <td align="center"><img src="docs/photos/22-backup.png" alt="Backup screen for export, import and sample data" width="100%"></td>
  </tr>
  <tr>
    <td align="center"><sub>Edit stock</sub></td>
    <td align="center"><sub>Settings</sub></td>
    <td align="center"><sub>Your vault</sub></td>
    <td align="center"><sub>Backup</sub></td>
  </tr>
</table>

<table>
  <tr>
    <td align="center"><img src="docs/photos/20-sync-lan.png" alt="Sync nearby on the local network" width="100%"></td>
    <td align="center"><img src="docs/photos/21-sync-qr.png" alt="Sync with a QR invite, end-to-end encrypted" width="100%"></td>
  </tr>
  <tr>
    <td align="center"><sub>Nearby (LAN) sync</sub></td>
    <td align="center"><sub>QR invite sync</sub></td>
  </tr>
</table>

## Pages and features

- **Journal** — period dropdown (Month, Week, Day, All time), six desktop
  metrics (Net P&L, win rate, profit factor, avg win, avg loss, trades), clean
  month calendar with per-day results and a `1W/1L` record on each trading day,
  a right-hand WEEK column with each week's net and win rate, always-visible
  month summary, trade log. Tap a date to filter that day and add a trade on
  it; dates older than yesterday or in the future ask for confirmation first.
  Tap a week cell or the month summary to open the deep analysis for that week
  or month: six KPIs, cumulative P&L chart with tap-to-inspect trades, win/loss
  donut, day-by-day bars, risk/reward stats and target R buckets, symbol
  breakdown, period facts and PDF sharing.
- **Ticket** — long-only trade form and detail: symbol, date, entry, stop,
  shares, filled %, outcome, result, R:R, times, notes and up to 12 screenshots.
  The **take-profit ladder** always shows a take-profit field (TP1) as soon as
  the form opens; **Add target** adds TP2 up to ten targets and the remove
  button appears once there is more than one. There is no separate exit price
  field: the highest take profit is the exit and drives the move, planned R:R
  and auto-calculated result. Trades saved by an older version with only an
  exit price show that price as TP1 when edited. The live ticket shows the
  result and R:R while you type. Edit, delete with undo, share as PDF.
- **PDF exports** — match the desktop sheets: trade ticket, day log, period
  report, strategy sheet, watchlist and stock sheet, and the all-time analysis
  sheet, with the VT badge header, A4 margins and brand footer.
- **Playbook** — strategy library and editor: name, thesis, profile rows,
  pre-trade checklist, seven rule sections (entry, exit, risk, management,
  no-go, mindset, review), reference screenshots and PDF sharing.
- **Analysis** — All time, 12 months, 90 days or 30 days. Twelve scorecard
  numbers, insight cards, equity and drawdown chart, outcome split, month,
  weekday and time-of-day bars, streaks, R-multiple buckets, symbol leaders and
  PDF sharing.
- **Consistency** — year map and month map, summary stats, day sheet, open a
  day in the journal, PDF sharing.
- **Watchlist** — status summary strip, upcoming reminders, search plus three
  dropdown filters (session, status, sort), pinned stocks with inline session
  and status dropdowns, stock detail with price ladder, thesis,
  triggers, notes, screenshots, reminder switch and PDF sharing.
- **Phone reminders** — local device notifications for watchlist stocks, sent
  with the app closed or the phone locked (exact alarm with an inexact
  fallback, restored after a reboot), now with the app's own notification sound
  (`android/app/src/main/res/raw/notification.mp3`, lowercase resource name).
  Android notification channels are immutable, so the custom sound ships on a
  new channel and the old channel is removed after reminders are rescheduled.
  **Changing the time takes two taps:** on a stock's detail screen tap the
  reminder time (it has a small pencil), choose the date in the date picker,
  choose the time in the time picker, and the reminder is switched on, saved
  and rescheduled. A time in the past is refused with a short message. The
  **Edit reminder** button still opens the full editor for the note and the
  other fields. The five reminder fields travel through sync and ZIP backups and
  merge into the same stock on the other device. **Settings → Phone reminders**
  sends a test notification (with the same sound) and opens the system
  notification settings when alerts are blocked. See
  [`docs/reminders-mobile.md`](docs/reminders-mobile.md).
- **Delete all data** — **Settings → Start fresh → Delete all data** opens a
  confirmation that lists the trades, strategies, watchlist stocks and
  screenshots it will remove. Confirming erases the vault documents, every
  screenshot and the device's scheduled notifications, cancels any running
  sync, resets the theme, display currency and watchlist visibility to their
  defaults, and leaves an empty journal. The device identity file
  (`.device.json`) is kept so sync still recognises this phone. The action
  cannot be undone; export a backup first if you may want your history later.
- **App icon and splash** — the white VT monogram on obsidian for Android
  (legacy + adaptive icon), iOS, web favicon/PWA icons and the app icon asset;
  the launch splash shows the monogram on obsidian.
- **Sync with another device** — same wire protocol and `vaulttrade://pair`
  QR invite as desktop: P-256 ECDH, HKDF, AES-256-GCM, token proof, sequence
  checks, manifest diff and merge. Nearby LAN mode (UDP discovery on 47823 and
  HTTP on the LAN) and QR host/guest mode. The QR invite is short (only `sid`,
  `tok`, `exp`, `fp`; about 145 characters), appears immediately, and the host
  starts the built-in relays in the background. Scanning a phone QR with
  another phone scans the invite with the system camera (`vaulttrade://pair`), or
  on desktop you can paste the link copied with **Copy invite link**. QR sync
  works on the same Wi-Fi and across different networks (for example home Wi-Fi
  to mobile data): on the same network the guest connects to the host's LAN
  addresses in the QR (older invites fall back to the UDP probe on port 47823),
  and across networks it connects through the built-in MQTT-over-TLS relays
  (EMQX and HiveMQ public test brokers, port 8883), each bounded by a hard
  6-second timeout that covers TCP, TLS and MQTT. Relays see only a random
  session topic and end-to-end encrypted envelopes; public test brokers have no
  uptime guarantee, and a self-hosted relay can be set at build time with
  `--dart-define=VT_SYNC_RELAY=...` (it is tried before the built-in relays).
  During a QR transfer both devices show the same 6-character safety code;
  Same-Network mode does not show it because both sides already confirm the
  device. A newer invite with extra query fields still pairs with an older app
  because unknown fields are ignored. The QR camera screen has close and torch
  buttons on dark circles. A desktop invite approved on the phone brings the
  desktop sync window forward with a notification.
- **Backup and restore** — full vault ZIP with `manifest.json`, the four JSON
  documents and every screenshot. **Export full vault** opens the system save
  dialog (`ACTION_CREATE_DOCUMENT` on Android) so you choose the folder and
  the ZIP is saved there as a normal file in Files; cancelling the dialog
  leaves everything unchanged. **Restore a backup** opens the file picker;
  import merges missing rows while existing local rows win, and a watchlist
  stock that exists on both sides merges its reminder fields with the same
  rule as sync. Legacy journal ZIP and plain `journal.json` import are also
  accepted.
- **Settings** — Daylight/Obsidian theme, display currency (155 ISO 4217
  currencies, from US Dollar and Euro to Albanian Lek ALL, with search and
  labels only, no conversion), Watchlist tab switch, phone reminder test, full
  vault backup, PDF exports, local vault facts, **Delete all data**, licence
  and notices.

## Vault data

On a phone the vault lives in the app documents folder:

```text
vault/
  journal.json       trades (desktop-compatible)
  strategies.json    playbook (desktop-compatible)
  watchlist.json     stocks and reminder fields (desktop-compatible)
  settings.json      theme, currency, watchlist flag
  .device.json       local device id and name (never synced, kept by Delete all data)
  screenshots/       PNG / JPEG / WebP attachments (max 8 MB each)
```

**Delete all data** removes every other file and folder in `vault/`, empties
`screenshots/` and writes fresh empty `journal.json`, `strategies.json`,
`watchlist.json` and default `settings.json`.

The browser preview stores the same documents in `localStorage`
(`vault.journal`, `vault.strategies`, `vault.watchlist`, `vault.settings`).
The app opens empty on first run. Demo data is never seeded by the app; it is
used only by the preview test helper (`tools/seed-demo.mjs`).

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
  photos/                 README photos and framed screenshots
  screenshots/            original screenshots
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

`node tools/verify-preview.mjs` serves `build/web` on a local port, drives it
with the `agent-browser` CLI at 390×844, records a trade, seeds the demo vault,
walks every page (including sync pages), checks text and browser errors, and
writes screenshots to `build/preview-shots/`.

## Platform notes and limits

- **Android** — label "Vault Trade Journal", `compileSdk = 37`, core library
  desugaring. Permissions: internet, network/Wi-Fi state, multicast, camera,
  notifications, boot completed, exact alarm, vibrate. Notification receivers
  are registered for scheduled and post-boot delivery. The notification icon
  is the drawable `ic_stat_vt` (kept in release builds by a manifest
  reference), the reminder sound is `res/raw/notification.mp3` used by the
  `watchlist_reminders_v2` channel, and the app receives `vaulttrade://pair`
  links. The channel is created on first reminder; changing the sound on a
  phone that already installed an older build needs the new channel id because
  Android channels cannot be edited after creation.
- **iOS** — `Info.plist` includes camera and local-network usage text.
  Building and running on iOS was not tested here (Windows host). iOS uses the
  system notification sound.
- **Web preview** — cannot schedule OS notifications, open the camera, run LAN
  sockets or QR hosting. Those controls explain the limit. Backup export
  downloads a ZIP; import and photo picking show a message in preview.
- **Not verified on hardware here** — real notification delivery and the
  custom sound on a physical Android phone, camera QR scan and scanner overlay,
  the system save dialog for ZIP export, cross-network QR sync between two
  devices, the `vaulttrade://pair` link, LAN sync between two devices, iOS
  build. See [`docs/reminders-mobile.md`](docs/reminders-mobile.md).

## Licence

GPL-3.0-only. See `LICENSE`, `NOTICE` and `THIRD-PARTY-NOTICES.md`. Bundled
font licences are in `licenses/` and the open-source package licence page is
available in the app under Settings → Licence & notices.
