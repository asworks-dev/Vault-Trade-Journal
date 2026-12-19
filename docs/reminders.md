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

- The app checks its own clock every 10 seconds while it is open.
- A reminder fires when the local time reaches `reminderDate` + `reminderTime`, within a 5-minute grace window. The window covers timer jitter and a briefly minimised window.
- If the computer was off or the app was closed when the time passed, the reminder does **not** fire later.
- When a reminder fires, the slot is saved to `reminderFiredFor` before the popup shows, so it fires once and does not repeat after a restart or reload.
- The popup shows the ticker, status, bias, catalyst, any entry/stop/target levels, the reminder note (or the next open trigger / thesis when no note is set), and the scheduled local time.
- A system notification with the same title and body is sent when the operating system allows notifications for the app.

## Mobile app integration (required)

**NOTE: the mobile app must integrate the same reminder fields.** The desktop app can only check while the PC is on; the mobile app is what makes reminders arrive when the PC is off.

When the mobile app is built it must:

1. Read and write the same fields on each watchlist item, so reminders set on desktop or mobile survive sync and ZIP backup.
2. Interpret `reminderDate` + `reminderTime` in the device's local time zone and schedule a local device notification for that moment.
3. Treat `reminderFiredFor` as the fired slot key: set it to `YYYY-MM-DDTHH:MM` after notifying, do not notify twice for the same slot, and clear it when the reminder fields are edited.
4. Use the same message parts: ticker, status, bias, catalyst, levels, and the note (or next open trigger / thesis).
5. Keep a reminder off when `reminderOn` is false or when the date/time is missing or invalid.
