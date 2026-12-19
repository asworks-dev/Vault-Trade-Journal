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

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  bool _tzReady = false;
  void Function(String? payload)? onTap;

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
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      );
      await _plugin.initialize(
        settings: settings,
        onDidReceiveNotificationResponse: (response) => onTap?.call(response.payload),
      );
      _ready = true;
    } catch (_) {
      _ready = false;
    }
  }

  Future<bool> requestPermission() async {
    if (kIsWeb) return false;
    await init();
    if (!_ready) return false;
    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
        final granted = await android?.requestNotificationsPermission();
        return granted ?? true;
      }
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
        final granted = await ios?.requestPermissions(alert: true, badge: true, sound: true);
        return granted ?? true;
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<String?> launchPayload() async {
    if (kIsWeb || !_ready) return null;
    try {
      final details = await _plugin.getNotificationAppLaunchDetails();
      if (details?.didNotificationLaunchApp == true) return details?.notificationResponse?.payload;
    } catch (_) {}
    return null;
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
          notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails(
              'watchlist_reminders',
              'Watchlist reminders',
              channelDescription: 'Reminders set on watchlist stocks',
              importance: Importance.high,
              priority: Priority.high,
              category: AndroidNotificationCategory.reminder,
              styleInformation: BigTextStyleInformation(''),
            ),
            iOS: DarwinNotificationDetails(presentAlert: true, presentSound: true, presentBadge: true),
          ),
        );
    try {
      try {
        await scheduleWith(AndroidScheduleMode.exactAllowWhileIdle);
      } catch (_) {
        // Exact alarms need a special Android grant. Inexact reminders still
        // fire in Doze mode, so a reminder is never silently lost.
        await scheduleWith(AndroidScheduleMode.inexactAllowWhileIdle);
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> cancel(int id) async {
    if (kIsWeb || !_ready) return;
    try {
      await _plugin.cancel(id: id);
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
