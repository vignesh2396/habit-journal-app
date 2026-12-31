import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';

import '../domain/dates.dart';
import '../domain/models/domain_models.dart';
import '../domain/streak_engine.dart';

/// Pushes a lightweight JSON summary of today's due habits to Android
/// `SharedPreferences` for the Kotlin `HabitWidgetProvider`, and listens for
/// widget launch/click deep links (`habitjournal://toggle?id=...`).
/// Clean no-op on Web.
class HomeWidgetService {
  HomeWidgetService._();

  static const _widgetDataKey = 'today_habits_json';
  static const _androidWidgetName = 'HabitWidgetProvider';

  static bool get _isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<void> syncTodaySummary({
    required List<Habit> habits,
    required List<HabitLog> logs,
    DateTime? today,
  }) async {
    if (!_isSupported) return;
    final refToday = LocalDate.dateOnly(today ?? LocalDate.today());
    final todayKey = LocalDate.format(refToday);

    final byHabit = <String, Map<String, HabitLog>>{};
    for (final l in logs) {
      if (l.isDeleted) continue;
      byHabit.putIfAbsent(l.habitId, () => {})[l.logDate] = l;
    }

    final summary = <Map<String, dynamic>>[];
    for (final h in habits.where((h) => !h.isDeleted && !h.isArchived)) {
      if (!StreakEngine.isDueOn(h, refToday)) continue;
      final status = StreakEngine.effectiveStatus(
        h,
        refToday,
        byHabit[h.id] ?? const {},
        today: refToday,
      );
      summary.add({
        'id': h.id,
        'name': h.name,
        'status': status.name,
        'color_hex': h.colorHex,
      });
    }

    try {
      await HomeWidget.saveWidgetData<String>(
        _widgetDataKey,
        jsonEncode({'date': todayKey, 'habits': summary}),
      );
      await HomeWidget.updateWidget(androidName: _androidWidgetName);
    } catch (_) {
      // Widget not placed on launcher yet — ignore cleanly.
    }
  }

  /// Checks cold-start launch URI and subscribes to foreground/background clicks.
  static StreamSubscription<Uri?>? listenToClicks({
    required void Function(Uri uri) onUri,
  }) {
    if (!_isSupported) return null;
    HomeWidget.initiallyLaunchedFromHomeWidget().then((uri) {
      if (uri != null) onUri(uri);
    }).catchError((_) {});

    return HomeWidget.widgetClicked.listen(
      (uri) {
        if (uri != null) onUri(uri);
      },
      onError: (_) {},
    );
  }
}
