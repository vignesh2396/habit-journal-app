import 'dates.dart';
import 'models/domain_models.dart';

/// Pure Dart schedule evaluation, streak calculator, and analytics engine.
///
/// Rules:
/// - `daily`: due every day >= `startDate`.
/// - `weekdays`: due Mon–Fri (ISO 1..5).
/// - `specific_days`: due if `date.weekday` in `scheduleDays`.
/// - `times_per_week`: evaluated per ISO week (Mon–Sun); week succeeds when
///   `doneCount >= targetPerWeek - skipCount` (clamped to >= 0).
/// - `skip` on a due day neither increments nor resets a streak.
/// - Completion % = `done / (done + missed)` (returns `null` when denom == 0).
/// - Past dates `< today` with no log row on a due day are treated as
///   implicitly `missed` without writing empty rows to the database.
/// - For `today`, an empty cell stays `pending` and does not break the active
///   streak until the next calendar day begins.
class StreakEngine {
  StreakEngine._();

  /// Returns whether [habit] is scheduled on calendar [date].
  static bool isDueOn(Habit habit, DateTime date) {
    final d = LocalDate.dateOnly(date);
    final start = LocalDate.tryParse(habit.startDate);
    if (start != null && d.isBefore(start)) return false;

    switch (habit.scheduleType) {
      case ScheduleType.daily:
        return true;
      case ScheduleType.weekdays:
        return d.weekday >= DateTime.monday && d.weekday <= DateTime.friday;
      case ScheduleType.specificDays:
        return habit.scheduleDays.contains(d.weekday);
      case ScheduleType.timesPerWeek:
        // Every day >= startDate is eligible toward the weekly quota.
        return true;
    }
  }

  /// Resolves the effective display/analytics status for [habit] on [date].
  static EffectiveDayStatus effectiveStatus(
    Habit habit,
    DateTime date,
    Map<String, HabitLog> logsByDate, {
    DateTime? today,
  }) {
    final d = LocalDate.dateOnly(date);
    final refToday = LocalDate.dateOnly(today ?? LocalDate.today());
    final key = LocalDate.format(d);
    final log = logsByDate[key];
    final validLog = (log != null && !log.isDeleted) ? log : null;

    if (validLog != null) {
      switch (validLog.status) {
        case LogStatus.done:
          return EffectiveDayStatus.done;
        case LogStatus.skip:
          return EffectiveDayStatus.skip;
        case LogStatus.missed:
          return EffectiveDayStatus.missed;
      }
    }

    if (!isDueOn(habit, d)) return EffectiveDayStatus.notDue;
    if (habit.scheduleType == ScheduleType.timesPerWeek) {
      // Weekly-target habits are only counted missed after the ISO week ends
      // if the week missed its target.
      return EffectiveDayStatus.pending;
    }
    if (d.isBefore(refToday)) return EffectiveDayStatus.missed;
    return EffectiveDayStatus.pending;
  }

  /// Calculates active streak, longest streak, and summary counts for [habit]
  /// across `[rangeStart, rangeEnd]` (defaults to `habit.startDate..today`).
  static HabitStats computeStats(
    Habit habit,
    Iterable<HabitLog> allLogsForHabit, {
    DateTime? rangeStart,
    DateTime? rangeEnd,
    DateTime? today,
  }) {
    final refToday = LocalDate.dateOnly(today ?? LocalDate.today());
    final habitStart = LocalDate.tryParse(habit.startDate) ?? refToday;
    final effectiveStart = rangeStart != null
        ? (LocalDate.dateOnly(rangeStart).isBefore(habitStart)
            ? habitStart
            : LocalDate.dateOnly(rangeStart))
        : habitStart;
    final effectiveEnd = LocalDate.dateOnly(rangeEnd ?? refToday);

    final byDate = <String, HabitLog>{};
    for (final log in allLogsForHabit) {
      if (log.habitId == habit.id && !log.isDeleted) {
        byDate[log.logDate] = log;
      }
    }

    if (habit.scheduleType == ScheduleType.timesPerWeek) {
      return _computeTimesPerWeekStats(
        habit,
        byDate,
        effectiveStart: effectiveStart,
        effectiveEnd: effectiveEnd,
        refToday: refToday,
      );
    }

    var dueDays = 0;
    var doneCount = 0;
    var skippedCount = 0;
    var missedCount = 0;

    final days = LocalDate.range(effectiveStart, effectiveEnd);
    for (final d in days) {
      final status = effectiveStatus(habit, d, byDate, today: refToday);
      if (status == EffectiveDayStatus.notDue) continue;
      if (status == EffectiveDayStatus.pending) continue;
      dueDays++;
      switch (status) {
        case EffectiveDayStatus.done:
          doneCount++;
        case EffectiveDayStatus.skip:
          skippedCount++;
        case EffectiveDayStatus.missed:
          missedCount++;
        default:
          break;
      }
    }

    // Streaks always look at full history from habit.startDate..refToday.
    final fullDays = LocalDate.range(habitStart, refToday);
    var running = 0;
    var longest = 0;
    for (final d in fullDays) {
      final status = effectiveStatus(habit, d, byDate, today: refToday);
      switch (status) {
        case EffectiveDayStatus.done:
          running++;
          if (running > longest) longest = running;
        case EffectiveDayStatus.skip:
        case EffectiveDayStatus.notDue:
        case EffectiveDayStatus.pending:
          // Skip/rest and pending today neither increment nor reset.
          break;
        case EffectiveDayStatus.missed:
          running = 0;
      }
    }

    // Active streak walks backward from refToday.
    var active = 0;
    for (var i = fullDays.length - 1; i >= 0; i--) {
      final status = effectiveStatus(habit, fullDays[i], byDate, today: refToday);
      if (status == EffectiveDayStatus.done) {
        active++;
      } else if (status == EffectiveDayStatus.skip ||
          status == EffectiveDayStatus.notDue ||
          (status == EffectiveDayStatus.pending && fullDays[i] == refToday)) {
        continue;
      } else {
        break;
      }
    }

    final denom = doneCount + missedCount;
    final rate = denom == 0 ? null : doneCount / denom;

    return HabitStats(
      habitId: habit.id,
      habitName: habit.name,
      dueDays: dueDays,
      doneCount: doneCount,
      skippedCount: skippedCount,
      missedCount: missedCount,
      activeStreak: active,
      longestStreak: longest,
      completionRate: rate,
    );
  }

  static HabitStats _computeTimesPerWeekStats(
    Habit habit,
    Map<String, HabitLog> byDate, {
    required DateTime effectiveStart,
    required DateTime effectiveEnd,
    required DateTime refToday,
  }) {
    final habitStart = LocalDate.tryParse(habit.startDate) ?? refToday;
    final target = habit.targetPerWeek.clamp(1, 7);

    // Aggregate counts within effectiveStart..effectiveEnd.
    var dueDays = 0;
    var doneCount = 0;
    var skippedCount = 0;
    var missedCount = 0;

    final startWeek = LocalDate.startOfIsoWeek(effectiveStart);
    final endWeek = LocalDate.startOfIsoWeek(effectiveEnd);
    final currentWeek = LocalDate.startOfIsoWeek(refToday);

    var cursor = startWeek;
    while (!cursor.isAfter(endWeek)) {
      var wkDone = 0;
      var wkSkip = 0;
      var wkExplicitMissed = 0;
      for (var i = 0; i < 7; i++) {
        final d = LocalDate.addDays(cursor, i);
        if (d.isBefore(effectiveStart) || d.isAfter(effectiveEnd)) continue;
        final log = byDate[LocalDate.format(d)];
        if (log != null && !log.isDeleted) {
          switch (log.status) {
            case LogStatus.done:
              wkDone++;
            case LogStatus.skip:
              wkSkip++;
            case LogStatus.missed:
              wkExplicitMissed++;
          }
        }
      }
      doneCount += wkDone;
      skippedCount += wkSkip;

      final adjustedTarget = (target - wkSkip).clamp(0, target);
      if (cursor.isBefore(currentWeek)) {
        final shortfall = (adjustedTarget - wkDone).clamp(0, adjustedTarget);
        missedCount += shortfall > wkExplicitMissed ? shortfall : wkExplicitMissed;
        dueDays += adjustedTarget;
      } else {
        missedCount += wkExplicitMissed;
        dueDays += adjustedTarget;
      }
      cursor = LocalDate.addDays(cursor, 7);
    }

    // Streak in consecutive successful ISO weeks from habitStart..currentWeek.
    final fullStartWeek = LocalDate.startOfIsoWeek(habitStart);
    final weekResults = <bool?>[]; // true=met, false=missed, null=in-progress/all-skipped
    var wCursor = fullStartWeek;
    while (!wCursor.isAfter(currentWeek)) {
      var wkDone = 0;
      var wkSkip = 0;
      for (var i = 0; i < 7; i++) {
        final d = LocalDate.addDays(wCursor, i);
        if (d.isBefore(habitStart) || d.isAfter(refToday)) continue;
        final log = byDate[LocalDate.format(d)];
        if (log != null && !log.isDeleted) {
          if (log.status == LogStatus.done) wkDone++;
          if (log.status == LogStatus.skip) wkSkip++;
        }
      }
      final adjustedTarget = (target - wkSkip).clamp(0, target);
      if (adjustedTarget == 0 && wkSkip > 0) {
        weekResults.add(null);
      } else if (wkDone >= adjustedTarget) {
        weekResults.add(true);
      } else if (wCursor == currentWeek) {
        weekResults.add(null);
      } else {
        weekResults.add(false);
      }
      wCursor = LocalDate.addDays(wCursor, 7);
    }

    var running = 0;
    var longest = 0;
    for (final r in weekResults) {
      if (r == true) {
        running++;
        if (running > longest) longest = running;
      } else if (r == false) {
        running = 0;
      }
    }

    var active = 0;
    for (var i = weekResults.length - 1; i >= 0; i--) {
      final r = weekResults[i];
      if (r == true) {
        active++;
      } else if (r == null) {
        continue;
      } else {
        break;
      }
    }

    final denom = doneCount + missedCount;
    final rate = denom == 0 ? null : doneCount / denom;

    return HabitStats(
      habitId: habit.id,
      habitName: habit.name,
      dueDays: dueDays,
      doneCount: doneCount,
      skippedCount: skippedCount,
      missedCount: missedCount,
      activeStreak: active,
      longestStreak: longest,
      completionRate: rate,
    );
  }

  /// Daily completion rate series over the last [days] calendar days.
  static List<CompletionPoint> dailySeries(
    List<Habit> habits,
    List<HabitLog> logs, {
    int days = 30,
    DateTime? today,
  }) {
    final refToday = LocalDate.dateOnly(today ?? LocalDate.today());
    final start = LocalDate.addDays(refToday, -(days - 1));
    final activeHabits = habits.where((h) => !h.isDeleted && !h.isArchived).toList();
    final logsByHabit = _indexLogsByHabit(logs);

    final out = <CompletionPoint>[];
    for (final d in LocalDate.range(start, refToday)) {
      var done = 0;
      var missed = 0;
      var skipped = 0;
      for (final h in activeHabits) {
        final st = effectiveStatus(h, d, logsByHabit[h.id] ?? const {}, today: refToday);
        if (st == EffectiveDayStatus.done) done++;
        if (st == EffectiveDayStatus.missed) missed++;
        if (st == EffectiveDayStatus.skip) skipped++;
      }
      final denom = done + missed;
      out.add(CompletionPoint(
        label: '${d.month}/${d.day}',
        dateKey: LocalDate.format(d),
        done: done,
        missed: missed,
        skipped: skipped,
        rate: denom == 0 ? null : done / denom,
      ));
    }
    return out;
  }

  /// Monthly completion rate points for the last 12 months (for habit detail or insights).
  static List<CompletionPoint> monthlySeries(
    List<Habit> habits,
    List<HabitLog> logs, {
    int months = 12,
    DateTime? today,
  }) {
    final refToday = LocalDate.dateOnly(today ?? LocalDate.today());
    final activeHabits = habits.where((h) => !h.isDeleted).toList();
    final logsByHabit = _indexLogsByHabit(logs);

    final out = <CompletionPoint>[];
    for (var i = months - 1; i >= 0; i--) {
      final firstOfMonth = DateTime(refToday.year, refToday.month - i, 1);
      final lastOfMonth = DateTime(firstOfMonth.year, firstOfMonth.month + 1, 0);
      final end = lastOfMonth.isAfter(refToday) ? refToday : lastOfMonth;
      var done = 0;
      var missed = 0;
      var skipped = 0;
      for (final d in LocalDate.range(firstOfMonth, end)) {
        for (final h in activeHabits) {
          final st = effectiveStatus(
            h,
            d,
            logsByHabit[h.id] ?? const {},
            today: refToday,
          );
          if (st == EffectiveDayStatus.done) done++;
          if (st == EffectiveDayStatus.missed) missed++;
          if (st == EffectiveDayStatus.skip) skipped++;
        }
      }
      final denom = done + missed;
      out.add(CompletionPoint(
        label: LocalDate.shortMonth(firstOfMonth.month),
        dateKey: LocalDate.format(firstOfMonth),
        done: done,
        missed: missed,
        skipped: skipped,
        rate: denom == 0 ? null : done / denom,
      ));
    }
    return out;
  }

  /// Day-of-week breakdown across the last [days] days.
  static List<WeekdayBreakdown> weekdayBreakdown(
    List<Habit> habits,
    List<HabitLog> logs, {
    int days = 90,
    DateTime? today,
  }) {
    final refToday = LocalDate.dateOnly(today ?? LocalDate.today());
    final start = LocalDate.addDays(refToday, -(days - 1));
    final activeHabits = habits.where((h) => !h.isDeleted && !h.isArchived).toList();
    final logsByHabit = _indexLogsByHabit(logs);

    final doneArr = List<int>.filled(8, 0);
    final missedArr = List<int>.filled(8, 0);
    final skipArr = List<int>.filled(8, 0);

    for (final d in LocalDate.range(start, refToday)) {
      for (final h in activeHabits) {
        final st = effectiveStatus(h, d, logsByHabit[h.id] ?? const {}, today: refToday);
        if (st == EffectiveDayStatus.done) doneArr[d.weekday]++;
        if (st == EffectiveDayStatus.missed) missedArr[d.weekday]++;
        if (st == EffectiveDayStatus.skip) skipArr[d.weekday]++;
      }
    }

    return [
      for (var w = 1; w <= 7; w++)
        WeekdayBreakdown(
          isoWeekday: w,
          label: LocalDate.shortWeekday(w),
          done: doneArr[w],
          missed: missedArr[w],
          skipped: skipArr[w],
        ),
    ];
  }

  static Map<String, Map<String, HabitLog>> _indexLogsByHabit(
    List<HabitLog> logs,
  ) {
    final map = <String, Map<String, HabitLog>>{};
    for (final log in logs) {
      if (log.isDeleted) continue;
      map.putIfAbsent(log.habitId, () => <String, HabitLog>{})[log.logDate] = log;
    }
    return map;
  }
}
