import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../domain/models/domain_models.dart';

/// Local reminder notification service.
///
/// Android-only; cleanly becomes a no-op on Web and unsupported platforms.
class NotificationService {
  NotificationService._();

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static const MethodChannel _tzChannel =
      MethodChannel('dev.local.habit_journal_app/timezone');

  static bool _initialized = false;
  static void Function(String route)? _onSelectRoute;
  static String? _pendingInitialRoute;

  static void setRouteHandler(void Function(String route)? handler) {
    _onSelectRoute = handler;
  }

  /// Returns and clears any route payload from a cold-start notification tap.
  static String? consumePendingRoute() {
    final route = _pendingInitialRoute;
    _pendingInitialRoute = null;
    return route;
  }

  static Future<void> initialize({
    void Function(String route)? onSelectRoute,
  }) async {
    if (onSelectRoute != null) {
      _onSelectRoute = onSelectRoute;
    }
    if (kIsWeb || _initialized) return;
    if (defaultTargetPlatform != TargetPlatform.android) return;

    tz.initializeTimeZones();
    await _configureLocalTimezone();

    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const settings = InitializationSettings(android: androidSettings);
    await _plugin.initialize(
      settings: settings,
      onDidReceiveNotificationResponse: (response) {
        _dispatchPayload(response.payload);
      },
    );

    try {
      final launchDetails = await _plugin.getNotificationAppLaunchDetails();
      if (launchDetails?.didNotificationLaunchApp == true) {
        final payload = launchDetails?.notificationResponse?.payload;
        if (_isValidRoute(payload)) {
          _pendingInitialRoute = payload;
        }
      }
    } catch (_) {
      // Ignore launch-detail lookup failures on unsupported test hosts.
    }

    _initialized = true;
  }

  static Future<void> _configureLocalTimezone() async {
    try {
      final tzName = await _tzChannel.invokeMethod<String>('getLocalTimezone');
      if (tzName != null && tzName.isNotEmpty) {
        tz.setLocalLocation(tz.getLocation(tzName));
        return;
      }
    } catch (_) {
      // Fall through to offset-based match.
    }

    // Fallback: pick first tz database location matching current device offset.
    final now = DateTime.now();
    final targetMs = now.timeZoneOffset.inMilliseconds;
    for (final location in tz.timeZoneDatabase.locations.values) {
      final offsetMs = tz.TZDateTime.from(now, location).timeZoneOffset.inMilliseconds;
      if (offsetMs == targetMs) {
        tz.setLocalLocation(location);
        return;
      }
    }
  }

  static bool _isValidRoute(String? payload) =>
      payload != null && payload.startsWith('/');

  static void _dispatchPayload(String? payload) {
    if (!_isValidRoute(payload)) return;
    final handler = _onSelectRoute;
    if (handler != null) {
      handler(payload!);
    } else {
      _pendingInitialRoute = payload;
    }
  }

  static Future<bool> requestPermissions() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return false;
    await initialize();
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    return (await android?.requestNotificationsPermission()) ?? false;
  }

  /// Schedules or cancels the single daily evening check-in notification.
  static Future<void> scheduleEveningCheckIn({
    required bool enabled,
    required String hhMm,
  }) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    await initialize();
    const id = 9000;
    if (!enabled) {
      await _plugin.cancel(id: id);
      return;
    }
    final parts = hhMm.split(':');
    final hour = parts.length == 2 ? (int.tryParse(parts[0]) ?? 20) : 20;
    final minute = parts.length == 2 ? (int.tryParse(parts[1]) ?? 30) : 30;
    final scheduled = _nextInstanceOfTime(hour, minute);
    await _plugin.zonedSchedule(
      id: id,
      title: 'Evening habit check-in',
      body: 'Review today’s habits and jot a quick journal entry.',
      scheduledDate: scheduled,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'daily_checkin',
          'Daily Check-in',
          channelDescription: 'Single evening reminder for habits and journal.',
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
      payload: '/today',
    );
  }

  /// Reschedules per-habit reminders for every habit with `reminderTime != null`.
  static Future<void> rescheduleHabitReminders(List<Habit> habits) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    await initialize();
    for (final h in habits) {
      final id = h.id.hashCode.abs() % 8000 + 100;
      if (h.isDeleted || h.isArchived || h.reminderTime == null) {
        await _plugin.cancel(id: id);
        continue;
      }
      final parts = h.reminderTime!.split(':');
      if (parts.length != 2) continue;
      final hour = int.tryParse(parts[0]);
      final minute = int.tryParse(parts[1]);
      if (hour == null || minute == null) continue;
      await _plugin.zonedSchedule(
        id: id,
        title: h.name,
        body: h.description.isEmpty ? 'Time to check off this habit.' : h.description,
        scheduledDate: _nextInstanceOfTime(hour, minute),
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'habit_reminders',
            'Habit Reminders',
            channelDescription: 'Per-habit daily reminders.',
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
          ),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.time,
        payload: '/habit/${h.id}',
      );
    }
  }

  static tz.TZDateTime _nextInstanceOfTime(int hour, int minute) {
    final now = tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
    if (scheduled.isBefore(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    return scheduled;
  }
}
