# Watchlist reminders

Each watchlist stock can hold one reminder. A reminder is a **local date and local time on the computer where Vault Trade Journal runs**, plus an optional short note.

## Stored fields

The reminder lives on the watchlist item (`watchlist.json`, and therefore in vault backups and sync snapshots):

| Field | Type | Meaning |
| --- | --- | --- |
| `reminderOn` | boolean | Reminder switch on the stock detail page. |
| `reminderDate` | string | Local calendar date, `YYYY-MM-DD`. |
| `reminderTime` | string | Local 24-hour time, `HH:MM`. |
| `reminderNote` | string | Optional message typed by the user (up to 200 characters). |
| `reminderFiredFor` | string | The slot that already fired, `YYYY-MM-DDTHH:MM`. Cleared when the user edits the reminder, so it can fire again. |

Older records without these fields are read with the defaults (`reminderOn: false`, empty strings).

## Desktop behaviour

- The Electron main process checks the clock every 10 seconds. It keeps running when the window is closed: closing the window hides it to the notification-area tray icon, and reminders keep firing until you choose **Quit** in the tray menu (or exit from the taskbar). If no tray icon can be created, the window closes and exits as before.
- A reminder fires when the local time reaches `reminderDate` + `reminderTime`, within a 5-minute grace window.
- If the computer was off or the app was not running when the time passed, the reminder does **not** fire later.
- When a reminder fires, the slot is saved to `reminderFiredFor` before anything is shown, so it fires once and does not repeat after a restart or reload.
- A native Windows notification is shown for every reminder, even when the window is hidden in the tray. Clicking it brings the window back. The window app also shows the in-app popup (ticker, status, bias, catalyst, entry/stop/target levels, the reminder note or the next open trigger / thesis, and the scheduled local time) as soon as it is visible.
- The packaged app sets the Windows AppUserModelId `com.vaulttrade.journal`, which Windows needs to show toasts for an installed app.
- **Settings → Reminders & alerts → Test alert** sends a test notification through the same channel, so you can confirm Windows notifications are allowed. If nothing appears, turn notifications on under Windows Settings → System → Notifications → Vault Trade Journal.
- **Settings → Backup & restore → Load sample data** adds sample stocks with upcoming reminders (three of the six) so reminders can be tried without typing.

## Mobile behaviour

- The Flutter app schedules a local device notification for every armed reminder with `flutter_local_notifications` (see `vault-trade-flutter/docs/reminders-mobile.md`). Notifications use the `ic_stat_vt` drawable, a high-importance `watchlist_reminders` channel and public lock-screen visibility, so they arrive when the app is closed or the phone is locked.
- Android first tries an exact alarm and falls back to an inexact allow-while-idle alarm when the exact-alarm grant is refused. The plugin's boot receiver re-schedules pending reminders after a reboot.
- **Settings → Phone reminders** (in the app: Settings → Phone reminders) asks for the permissions and immediately posts a test notification, so you can confirm alerts work on the device.

## Reminders through sync and ZIP backups

The five reminder fields live on the watchlist item, so they are part of `watchlist.json` in both the ZIP backup and the encrypted sync snapshot. When a sync or a backup import meets a stock that already exists on the device (same id), the local row keeps its other fields, and the reminder fields are merged with the same rule on both platforms:

- a pending reminder (switched on, valid slot, `reminderFiredFor` does not match the slot) wins over no pending reminder;
- if both copies have a different pending reminder, the earlier slot is kept on both devices;
- if neither is pending, the copy with the later `reminderFiredFor` wins.

The rule does not depend on which device is local, so repeated syncs converge and never ping-pong. The database is not consulted for the merge (a past slot still counts as pending until it fires), so the result is the same whenever the merge runs.
