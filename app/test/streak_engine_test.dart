import 'package:habit_journal_app/domain/dates.dart';
import 'package:habit_journal_app/domain/models/domain_models.dart';
import 'package:habit_journal_app/domain/streak_engine.dart';
import 'package:test/test.dart';

Habit _habit({
  String id = 'hab000000000001',
  String name = 'Run',
  ScheduleType schedule = ScheduleType.daily,
  List<int> days = const [1, 2, 3, 4, 5, 6, 7],
  int targetPerWeek = 7,
  String startDate = '2026-12-20',
}) =>
    Habit(
      id: id,
      owner: 'local',
      name: name,
      scheduleType: schedule,
      scheduleDays: days,
      targetPerWeek: targetPerWeek,
      startDate: startDate,
      clientUpdatedAt: '2026-12-27T00:00:00Z',
    );

HabitLog _log(String habitId, String date, LogStatus status, {String note = ''}) =>
    HabitLog(
      id: 'log${date.replaceAll('-', '')}0001',
      owner: 'local',
      habitId: habitId,
      logDate: date,
      status: status,
      note: note,
      clientUpdatedAt: '2026-12-27T00:00:00Z',
    );

void main() {
  final today = DateTime(2026, 12, 27); // Sunday

  group('StreakEngine - daily & skip rules', () {
    test('skip neither increments nor resets streak, and pending today keeps streak alive', () {
      final h = _habit(startDate: '2026-12-22');
      final logs = [
        _log(h.id, '2026-12-22', LogStatus.done),
        _log(h.id, '2026-12-23', LogStatus.done),
        _log(h.id, '2026-12-24', LogStatus.skip), // rest day
        _log(h.id, '2026-12-25', LogStatus.done),
        _log(h.id, '2026-12-26', LogStatus.done),
        // 2026-12-27 (today) intentionally empty -> pending
      ];

      final stats = StreakEngine.computeStats(h, logs, today: today);
      expect(stats.activeStreak, 4);
      expect(stats.longestStreak, 4);
      expect(stats.doneCount, 4);
      expect(stats.skippedCount, 1);
      expect(stats.missedCount, 0);
      expect(stats.completionRate, 1.0);
    });

    test('missing past due day counts implicitly as missed and breaks streak', () {
      final h = _habit(startDate: '2026-12-22');
      final logs = [
        _log(h.id, '2026-12-22', LogStatus.done),
        _log(h.id, '2026-12-23', LogStatus.done),
        // 2026-12-24 missing -> implicitly missed
        _log(h.id, '2026-12-25', LogStatus.done),
        _log(h.id, '2026-12-26', LogStatus.done),
      ];

      final stats = StreakEngine.computeStats(h, logs, today: today);
      expect(stats.activeStreak, 2);
      expect(stats.longestStreak, 2);
      expect(stats.missedCount, 1);
      expect(stats.completionRate, closeTo(4 / 5, 0.0001));
    });

    test('completion rate is null when done + missed == 0', () {
      final h = _habit(startDate: '2026-12-26');
      final logs = [_log(h.id, '2026-12-26', LogStatus.skip)];
      final stats = StreakEngine.computeStats(h, logs, today: today);
      expect(stats.completionRate, isNull);
    });
  });

  group('StreakEngine - weekdays & specific_days', () {
    test('weekdays habit ignores Saturday and Sunday', () {
      // Dec 21-25 = Mon-Fri, Dec 26 = Sat, Dec 27 = Sun
      final h = _habit(
        schedule: ScheduleType.weekdays,
        startDate: '2026-12-21',
      );
      expect(StreakEngine.isDueOn(h, DateTime(2026, 12, 25)), isTrue);
      expect(StreakEngine.isDueOn(h, DateTime(2026, 12, 26)), isFalse);
      expect(StreakEngine.isDueOn(h, DateTime(2026, 12, 27)), isFalse);

      final logs = [
        _log(h.id, '2026-12-21', LogStatus.done),
        _log(h.id, '2026-12-22', LogStatus.done),
        _log(h.id, '2026-12-23', LogStatus.done),
        _log(h.id, '2026-12-24', LogStatus.done),
        _log(h.id, '2026-12-25', LogStatus.done),
      ];
      final stats = StreakEngine.computeStats(h, logs, today: today);
      expect(stats.activeStreak, 5);
      expect(stats.dueDays, 5);
      expect(stats.missedCount, 0);
    });

    test('specific_days habit only evaluates listed ISO weekdays', () {
      final h = _habit(
        schedule: ScheduleType.specificDays,
        days: [2, 4], // Tue, Thu
        startDate: '2026-12-21',
      );
      expect(StreakEngine.isDueOn(h, DateTime(2026, 12, 22)), isTrue); // Tue
      expect(StreakEngine.isDueOn(h, DateTime(2026, 12, 23)), isFalse); // Wed
      expect(StreakEngine.isDueOn(h, DateTime(2026, 12, 24)), isTrue); // Thu

      final logs = [
        _log(h.id, '2026-12-22', LogStatus.done),
        _log(h.id, '2026-12-24', LogStatus.done),
      ];
      final stats = StreakEngine.computeStats(h, logs, today: today);
      expect(stats.activeStreak, 2);
      expect(stats.dueDays, 2);
    });
  });

  group('StreakEngine - times_per_week', () {
    test('counts consecutive successful ISO weeks and lowers target on skip', () {
      final h = _habit(
        schedule: ScheduleType.timesPerWeek,
        targetPerWeek: 3,
        startDate: '2026-12-07', // Mon of W50
      );
      final logs = [
        // W50 (Dec 7-13): 3 done -> success
        _log(h.id, '2026-12-07', LogStatus.done),
        _log(h.id, '2026-12-09', LogStatus.done),
        _log(h.id, '2026-12-11', LogStatus.done),
        // W51 (Dec 14-20): 2 done + 1 skip -> adjusted target 2 -> success
        _log(h.id, '2026-12-14', LogStatus.done),
        _log(h.id, '2026-12-16', LogStatus.skip),
        _log(h.id, '2026-12-18', LogStatus.done),
        // W52 (Dec 21-27, current week): 1 done so far -> pending
        _log(h.id, '2026-12-22', LogStatus.done),
      ];

      final stats = StreakEngine.computeStats(h, logs, today: today);
      expect(stats.activeStreak, 2);
      expect(stats.longestStreak, 2);
      expect(stats.missedCount, 0);
    });
  });

  group('LocalDate parsing', () {
    test('parses Excel serial dates, ISO, dd/mm/yyyy, and tab hints', () {
      expect(LocalDate.tryParseFlexible('2026-12-27'), DateTime(2026, 12, 27));
      expect(LocalDate.tryParseFlexible('27/12/2026'), DateTime(2026, 12, 27));
      expect(LocalDate.tryParseFlexible('46023'), DateTime(2026, 1, 1));
      final hint = LocalDate.inferYearMonthFromTab('Jan 2025');
      expect(hint.year, 2025);
      expect(hint.month, 1);
      expect(
        LocalDate.tryParseFlexible('15', hintYear: hint.year, hintMonth: hint.month),
        DateTime(2025, 1, 15),
      );
    });
  });
}
