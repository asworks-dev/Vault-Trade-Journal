// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Local device notifications for watchlist reminders.
///
/// Each stock gets a stable numeric notification id derived from its item id,
/// so re-saving a stock replaces its old schedule instead of duplicating it.
/// The browser preview cannot schedule OS notifications; it returns false and
/// the in-app reminder host still works while the tab is open.
class NotificationService {
  NotificationService();

  /// White-on-transparent drawable in res/drawable/ic_stat_vt.png. Android
  /// needs a drawable resource name here: a `@mipmap/...` value fails the
  /// plugin's icon check during initialize and no notification is ever posted.
  static const String androidIcon = 'ic_stat_vt';

  /// Android channels are immutable once created, so the custom notification
  /// sound ships on a new channel id; the old channel is deleted after the
  /// reminders are rescheduled onto this one.
  static const String channelId = 'watchlist_reminders_v2';
  static const String legacyChannelId = 'watchlist_reminders';
  static const String soundResource = 'notification';

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  bool _tzReady = false;
  String? lastError;
  void Function(String? payload)? onTap;

  bool get ready => _ready;

  Future<void> init() async {
    if (_ready || kIsWeb) return;
    try {
      if (!_tzReady) {
        tzdata.initializeTimeZones();
        final info = await FlutterTimezone.getLocalTimezone();
        try {
          tz.setLocalLocation(tz.getLocation(info.identifier));
        } catch (_) {
          // Unknown zone name: keep the package's default until next launch.
        }
        _tzReady = true;
      }
      const settings = InitializationSettings(
        android: AndroidInitializationSettings(androidIcon),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      );
      final started = await _plugin.initialize(
        settings: settings,
        onDidReceiveNotificationResponse: (response) => onTap?.call(response.payload),
      );
      _ready = started != false;
      lastError = _ready ? null : 'the notification service did not start';
    } catch (error) {
      _ready = false;
      lastError = '$error';
    }
  }

  AndroidNotificationDetails _androidDetails() => const AndroidNotificationDetails(
        channelId,
        'Watchlist reminders',
        channelDescription: 'Reminders set on watchlist stocks',
        icon: androidIcon,
        importance: Importance.high,
        priority: Priority.high,
        category: AndroidNotificationCategory.reminder,
        visibility: NotificationVisibility.public,
        playSound: true,
        sound: RawResourceAndroidNotificationSound(soundResource),
        ticker: 'Watchlist reminder',
        styleInformation: BigTextStyleInformation(''),
      );

  /// Removes the old channel that used the system default sound.
  Future<void> dropLegacyChannel() async {
    if (kIsWeb || !_ready || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      await android?.deleteNotificationChannel(channelId: legacyChannelId);
    } catch (_) {}
  }

  NotificationDetails get _details => NotificationDetails(
        android: _androidDetails(),
        iOS: const DarwinNotificationDetails(presentAlert: true, presentSound: true, presentBadge: true),
      );

  /// Asks for notification permission (Android 13+ / iOS) and, when Android
  /// needs it, for the exact-alarm grant so a reminder fires at its minute.
  /// Returns false when notifications are blocked or the service failed to start.
  Future<bool> requestPermission() async {
    if (kIsWeb) return false;
    await init();
    if (!_ready) return false;
    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
        final granted = await android?.requestNotificationsPermission();
        if (granted == false) return false;
        try {
          final exact = await android?.canScheduleExactNotifications();
          if (exact == false) await android?.requestExactAlarmsPermission();
        } catch (_) {
          // No exact-alarm grant: reminders fall back to an inexact schedule.
        }
        return true;
      }
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
        final granted = await ios?.requestPermissions(alert: true, badge: true, sound: true);
        return granted ?? true;
      }
      return true;
    } catch (error) {
      lastError = '$error';
      return false;
    }
  }

  /// Opens this app's notification settings page so the user can allow them.
  Future<void> openSystemSettings() async {
    if (kIsWeb || !_ready) return;
    try {
      await _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.openAppNotificationSettings();
    } catch (_) {}
  }

  Future<String?> launchPayload() async {
    if (kIsWeb || !_ready) return null;
    try {
      final details = await _plugin.getNotificationAppLaunchDetails();
      if (details?.didNotificationLaunchApp == true) return details?.notificationResponse?.payload;
    } catch (_) {}
    return null;
  }

  /// Posts a notification right away; used by the Settings test action so the
  /// user can see that alerts really arrive on this phone.
  Future<bool> showNow({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    if (kIsWeb) return false;
    await init();
    if (!_ready) return false;
    try {
      await _plugin.show(id: id, title: title, body: body, payload: payload, notificationDetails: _details);
      lastError = null;
      return true;
    } catch (error) {
      lastError = '$error';
      return false;
    }
  }

  /// Schedules one reminder at its local date + time. Returns false when the
  /// platform cannot schedule notifications.
  Future<bool> schedule({
    required int id,
    required DateTime at,
    required String title,
    required String body,
    required String payload,
  }) async {
    if (kIsWeb) return false;
    await init();
    if (!_ready) return false;
    Future<void> scheduleWith(AndroidScheduleMode mode) => _plugin.zonedSchedule(
          id: id,
          scheduledDate: tz.TZDateTime.from(at, tz.local),
          title: title,
          body: body,
          payload: payload,
          androidScheduleMode: mode,
          notificationDetails: _details,
        );
    try {
      try {
        await scheduleWith(AndroidScheduleMode.exactAllowWhileIdle);
      } catch (_) {
        // Exact alarms need a special Android grant. Inexact reminders still
        // fire in Doze mode, so a reminder is never silently lost.
        await scheduleWith(AndroidScheduleMode.inexactAllowWhileIdle);
      }
      lastError = null;
      return true;
    } catch (error) {
      lastError = '$error';
      return false;
    }
  }

  Future<void> cancel(int id) async {
    if (kIsWeb || !_ready) return;
    try {
      await _plugin.cancel(id: id);
    } catch (_) {}
  }

  /// Removes every posted or scheduled notification from this app.
  Future<void> cancelAll() async {
    if (kIsWeb || !_ready) return;
    try {
      await _plugin.cancelAll();
    } catch (_) {}
    try {
      await _plugin.cancelAllPendingNotifications();
    } catch (_) {}
  }

  /// Stable 31-bit positive id from the random item id. Collision risk for a
  /// watchlist of <= 500 items is negligible; the fired-slot key still stops
  /// duplicate in-app reminders.
  static int idForItem(String itemId) {
    var hash = 2166136261;
    for (final unit in itemId.codeUnits) {
      hash ^= unit;
      hash = (hash * 16777619) & 0x7fffffff;
    }
    return hash == 0 ? 1 : hash;
  }
}
