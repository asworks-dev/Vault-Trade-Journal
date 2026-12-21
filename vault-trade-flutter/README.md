# Vault Trade Journal — mobile (Flutter)

A local-first trading journal for phones, rebuilt from the Vault Trade Journal
desktop app 2.3.3. It uses the same vault files and the same encrypted sync
protocol as desktop. The phone UI uses the desktop palette and sharp clean
style: white and cobalt blue in light mode, obsidian black and electric
turquoise in dark mode (Ink · Obsidian), the real VT logo, Manrope UI text and
JetBrains Mono numbers, a glass top bar with a settings gear and a floating
glass island bottom nav with icon-only tabs that reveal the active tab name in
the accent colour. The launcher icon and splash use the VT monogram on
obsidian. Version 3.1.3+7.

No account, no cloud, no tracking. AS Works, GPL-3.0-only.

## Download

- **Android APK:** [Vault-Trade-Journal-Mobile-3.1.3.apk](https://github.com/asworks-dev/Vault-Trade-Journal/releases/download/v3.1.3/Vault-Trade-Journal-Mobile-3.1.3.apk) (81.1 MB)
- **Mobile source archive (tar.gz):** [Vault-Trade-Journal-Mobile-3.1.3-source.tar.gz](https://github.com/asworks-dev/Vault-Trade-Journal/releases/download/v3.1.3/Vault-Trade-Journal-Mobile-3.1.3-source.tar.gz)
- **Mobile source archive (ZIP for Windows):** [Vault-Trade-Journal-Mobile-3.1.3-source.zip](https://github.com/asworks-dev/Vault-Trade-Journal/releases/download/v3.1.3/Vault-Trade-Journal-Mobile-3.1.3-source.zip)
- **SHA-256 checksum:** [SHA256SUMS.txt](https://github.com/asworks-dev/Vault-Trade-Journal/releases/download/v3.1.3/SHA256SUMS.txt)
- **All releases:** [Releases](https://github.com/asworks-dev/Vault-Trade-Journal/releases)

The APK is signed with the Flutter debug keystore. It installs on a phone but is
not Play Store signed. Allow installs from this source on your phone when asked.

## Screenshots

| Journal calendar | Obsidian dark journal |
| --- | --- |
| ![Journal calendar with the week column, W/L badges and month summary](docs/screenshots/journal-calendar.png) | ![Obsidian dark journal](docs/screenshots/journal-obsidian.png) |

| Week deep analysis | Watchlist |
| --- | --- |
| ![Week deep analysis with KPIs, P&L chart, win/loss donut and day bars](docs/screenshots/week-analysis.png) | ![Compact watchlist with reminders, filters and stock cards](docs/screenshots/watchlist.png) |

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
  targets (highest target is the exit), shares, filled %, outcome, result, R:R,
  times, notes and up to 12 screenshots. The live ticket shows the result and
  R:R while you type. Edit, delete with undo, share as PDF.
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
  fallback, restored after a reboot). The five reminder fields travel through
  sync and ZIP backups and merge into the same stock on the other device.
  **Settings → Phone reminders** sends a test notification and opens the
  system notification settings when alerts are blocked. See
  [`docs/reminders-mobile.md`](docs/reminders-mobile.md).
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
  to mobile data): on the same network the guest finds the host with a UDP probe
  on port 47823, and across networks it connects through the built-in
  MQTT-over-TLS relays (EMQX and HiveMQ public test brokers, port 8883), each
  bounded by a hard 6-second timeout that covers TCP, TLS and MQTT. Relays see
  only a random session topic and end-to-end encrypted envelopes; public test
  brokers have no uptime guarantee, and a self-hosted relay can be set at build
  time with `--dart-define=VT_SYNC_RELAY=...` (it is tried before the built-in
  relays). During a QR transfer both devices show the same 6-character safety
  code; Same-Network mode does not show it because both sides already confirm
  the device. A newer invite with extra query fields still pairs with an older
  app because unknown fields are ignored. The QR camera screen has close and torch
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
- **Settings** — Paper/Ink theme, display currency (155 ISO 4217
  currencies, from US Dollar and Euro to Albanian Lek ALL, with search and
  labels only, no conversion), Watchlist tab switch, sync entry, reminder test, full vault
  backup, PDF, local vault facts, licence and notices. Appearance offers
  Paper (Daylight) and Ink (Obsidian). Your vault rows show the bold value on
  the left and the muted label on the right.

## Vault data

On a phone the vault lives in the app documents folder:

```
vault/
  journal.json       trades (desktop-compatible)
  strategies.json    playbook (desktop-compatible)
  watchlist.json     stocks and reminder fields (desktop-compatible)
  settings.json      theme, currency, watchlist flag
  .device.json       local device id and name (never synced)
  screenshots/       PNG / JPEG / WebP attachments (max 8 MB each)
```

The browser preview stores the same documents in `localStorage`
(`vault.journal`, `vault.strategies`, `vault.watchlist`, `vault.settings`).
The app opens empty on first run. Demo data is never seeded by the app; it is
used only by the preview test helper (`tools/seed-demo.mjs`).

## Project layout

```
lib/
  main.dart, app.dart, app_info.dart
  theme/                  design tokens, light and dark palettes, type
  models/                 vault models
  logic/                  defaults, normalizers, R:R, metrics, analysis,
                          calendar, reminders, PDF reports, backup transfer,
                          sync crypto, sync protocol, sync URI, desktop compat
  data/                   controller and native / web vault backends
  services/               local notification service
  widgets/                buttons, fields, sheets, cards, charts, toast
  screens/                splash, shell, journal, ticket form/detail,
                          period analysis, all-time analysis, consistency,
                          playbook, watchlist, stock detail/editor, settings,
                          sync, QR scanner
test/                     logic, sync, compatibility and widget tests
tools/
  serve-web.mjs           static server for build/web
  seed-demo.mjs           preview-only demo vault
  verify-preview.mjs      phone-viewport end-to-end preview check
docs/reminders-mobile.md  reminder design, limits and phone test steps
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
  reference), and the app receives `vaulttrade://pair` links.
- **iOS** — `Info.plist` includes camera and local-network usage text.
  Building and running on iOS was not tested here (Windows host).
- **Web preview** — cannot schedule OS notifications, open the camera, run LAN
  sockets or QR hosting. Those controls explain the limit. Backup export
  downloads a ZIP; import and photo picking show a message in preview.
- **Not verified on hardware here** — real notification delivery, camera QR
  scan and scanner overlay, the system save dialog for ZIP export, cross-network
  QR sync between two devices, the `vaulttrade://pair` link, LAN sync between
  two devices, iOS build. See [`docs/reminders-mobile.md`](docs/reminders-mobile.md).

## Licence

GPL-3.0-only. See `LICENSE`, `NOTICE` and `THIRD-PARTY-NOTICES.md`. Bundled
font licences are in `licenses/` and the open-source package licence page is
available in the app under Settings → Licence & notices.
