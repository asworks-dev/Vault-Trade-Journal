# Phone reminders on mobile

Vault Trade Journal sends watchlist reminders as local notifications on the
phone. No server, account or push service is involved. The desktop app and the
mobile app store the same five reminder fields on every watchlist stock:

| Field | Meaning |
| --- | --- |
| `reminderOn` | The switch on the stock. |
| `reminderDate` | Local date, `YYYY-MM-DD`. |
| `reminderTime` | Local time, `HH:MM` (24-hour). |
| `reminderNote` | Optional message text. |
| `reminderFiredFor` | Slot key (`YYYY-MM-DDTHH:MM`) already delivered. |

`watchlist.json` stays compatible with the desktop app (2.3.6).

## How a reminder is scheduled

1. You turn on **Reminder** in the stock editor and pick a date and time.
2. On save, the app asks for notification permission on Android 13+ and iOS.
3. The app schedules one local notification with `flutter_local_notifications`
   and `timezone`.
   - Notification small icon: the drawable `res/drawable/ic_stat_vt.png`
     (white VT monogram). It must be a drawable name: a `@mipmap/...` value
     fails the plugin's icon check during initialize and nothing is ever
     scheduled.
   - Channel: `watchlist_reminders` ("Watchlist reminders", high importance,
     public lock-screen visibility).
   - Notification id: a stable 31-bit hash of the stock id, so saving the same
     stock again replaces its old schedule.
   - Android first tries `exactAllowWhileIdle` (needs the exact-alarm grant).
     If that is refused, it falls back to `inexactAllowWhileIdle`. The
     reminder can be a few minutes late in that mode, but it is not lost.
   - The notification uses the stock's next open trigger or note as its body.
4. Tapping the notification opens the app on that stock's detail page.

Editing or deleting a stock cancels its old schedule and arms the new one.
The Android manifest declares `POST_NOTIFICATIONS`, `RECEIVE_BOOT_COMPLETED`
and `SCHEDULE_EXACT_ALARM`. The plugin's scheduled-notification and boot
receivers are registered, so Android can restore pending reminders after a
reboot.

## In-app reminder check and duplicates

The controller runs a light timer while the app is open. When a valid slot is
due, it writes `reminderFiredFor` to `watchlist.json` first, then shows the
in-app alert. The system notification comes from the schedule above, not from
this timer. Because the slot is saved, the same reminder does not repeat in
the app after a restart. A later slot is a different key and fires normally.
Changing the date, time or message, or turning the reminder on again, clears
the fired key.

The Watchlist page lists armed reminders under **Upcoming reminders** and on
the stock detail page under **Phone reminder**.

## What is not scheduled

- Reminders with no date, no time, an invalid slot, or a time already in the
  past. The editor shows the reason and saves only when the slot is valid.
- Reminders when the switch is off or the stock was deleted.
- The browser preview (`flutter run -d chrome`, the static web preview):
  browsers cannot schedule local OS notifications here. The app returns
  "not scheduled" and keeps the in-app reminder banner while the tab is open.
  All reminders work in the installed Android app.

## Time zones

Slot times are local device times. The app loads the phone's current time
zone at startup with `flutter_timezone` and schedules in that zone. If you
travel across time zones while a reminder is armed, check the reminder time
after the next app start; re-save the stock to arm it in the new zone.

## Limits and things to check on a real phone

- This repository has automated tests for slot parsing, scheduling
  decisions, fired-slot persistence and the controller, but no physical phone
  run was done here. Real notification delivery, permission dialogs, Doze
  timing and the boot receiver need one manual check on hardware.
- **Settings → Phone reminders** sends an immediate test notification. If
  it does not appear, the app opens this app's notification settings page so
  notifications can be allowed.
- Some Android makers block exact alarms by default. The fallback still
  delivers, but not to the minute.
- The desktop app and the mobile app share the same five reminder fields
  through sync and ZIP backups; a reminder set on one device is merged into
  the same stock on the other device.

## Manual phone test

1. Install the debug APK.
2. Open **Watchlist → Add stock**, enter a ticker, turn on **Reminder**, pick
   a time two minutes ahead, and save. Allow notifications when asked.
3. Lock the phone. The notification must arrive at the chosen time.
4. Tap it. The stock detail page must open.
5. Open the same stock, change the time, save. The old notification must not
   arrive; the new one must.
6. Restart the phone with a future reminder armed. The reminder must still
   arrive.
