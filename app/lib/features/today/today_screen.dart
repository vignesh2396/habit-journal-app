import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/state/app_controller.dart';
import '../../domain/dates.dart';
import '../../domain/models/domain_models.dart';
import '../../domain/streak_engine.dart';
import '../shared/menu_button.dart';
import '../shared/status_glyphs.dart';

/// Today screen combining the minimalist 5-day Habit × Day card list
/// inspired by our clean-room study with streak badges, quick notes,
/// and one-tap access to today's journal entry.
class TodayScreen extends ConsumerWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appControllerProvider);
    final controller = ref.read(appControllerProvider.notifier);
    final theme = Theme.of(context);
    final isWide = MediaQuery.sizeOf(context).width >= AppTokens.navRailBreakpoint;
    final today = LocalDate.today();
    final todayKey = LocalDate.format(today);
    final visibleDays = List<DateTime>.generate(
      5,
      (i) => LocalDate.addDays(today, i - 4),
    );
    final habits = state.activeHabits;

    Future<void> openAddHabit() async {
      final res = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (_) => const HabitEditorDialog(),
      );
      if (res != null) {
        await controller.createHabit(
          name: res['name'] as String,
          description: res['description'] as String,
          colorHex: res['colorHex'] as String,
          scheduleType: res['scheduleType'] as ScheduleType,
          scheduleDays: res['scheduleDays'] as List<int>,
          targetPerWeek: res['targetPerWeek'] as int,
          reminderTime: res['reminderTime'] as String?,
        );
      }
    }

    Future<void> openCellNote(Habit habit, DateTime day) async {
      final key = LocalDate.format(day);
      final existing = state.logsForHabit(habit.id)[key];
      final res = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (_) => LogCellDialog(
          habitName: habit.name,
          dateKey: key,
          initialStatus: existing?.status ?? LogStatus.done,
          initialNote: existing?.note ?? '',
        ),
      );
      if (res != null) {
        await controller.setLog(
          habitId: habit.id,
          dateKey: key,
          status: res['status'] as LogStatus,
          note: res['note'] as String,
        );
      }
    }

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: AppTokens.listMaxWidth),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Header row matching captured layout (title left, menu right)
                  Row(
                    children: [
                      InkWell(
                        borderRadius: BorderRadius.circular(4),
                        onTap: () => context.go('/today'),
                        child: Text(
                          'Habits',
                          style: theme.textTheme.headlineSmall,
                        ),
                      ),
                      const Spacer(),
                      if (isWide)
                        IconButton(
                          tooltip: state.showJournalSplitPane
                              ? 'Hide journal pane'
                              : 'Open journal pane',
                          icon: Icon(
                            state.showJournalSplitPane
                                ? Icons.vertical_split
                                : Icons.edit_note_outlined,
                            size: 22,
                            color: state.showJournalSplitPane
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                          onPressed: controller.toggleJournalSplitPane,
                        ),
                      HeaderMenuButton(onAddHabit: openAddHabit),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Date column headers (Wed 23 .. Sun 27)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        const Expanded(child: SizedBox()),
                        for (final day in visibleDays)
                          SizedBox(
                            width: 40,
                            child: Column(
                              children: [
                                Text(
                                  LocalDate.shortWeekday(day.weekday),
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontWeight: LocalDate.format(day) == todayKey
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                  ),
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  '${day.day}',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontWeight: LocalDate.format(day) == todayKey
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),

                  if (habits.isEmpty)
                    BeaverCard(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        children: [
                          Icon(
                            Icons.checklist_rounded,
                            size: 36,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'No habits yet',
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Add your first habit or import history from Excel in Settings.',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall,
                          ),
                          const SizedBox(height: 14),
                          FilledButton.icon(
                            onPressed: openAddHabit,
                            icon: const Icon(Icons.add, size: 18),
                            label: const Text('Add Habit'),
                          ),
                        ],
                      ),
                    )
                  else
                    for (final habit in habits) ...[
                      _HabitRowCard(
                        habit: habit,
                        visibleDays: visibleDays,
                        logsByDate: state.logsForHabit(habit.id),
                        allLogs: state.logs,
                        today: today,
                        onOpenDetail: () => context.go('/habit/${habit.id}'),
                        onToggleDay: (d) => controller.toggleDone(
                          habit.id,
                          LocalDate.format(d),
                        ),
                        onLongPressDay: (d) => openCellNote(habit, d),
                      ),
                      const SizedBox(height: 4),
                    ],

                  const SizedBox(height: 12),

                  // Jump-to-today journal subtle footer card
                  BeaverCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    onTap: () => context.go('/journal/$todayKey'),
                    child: Row(
                      children: [
                        Icon(
                          Icons.book_outlined,
                          size: 18,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            state.journalForDate(todayKey) != null &&
                                    !state.journalForDate(todayKey)!.isEmpty
                                ? 'Today’s journal started · Open entry'
                                : 'Write today’s journal entry',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        Icon(
                          Icons.chevron_right,
                          size: 18,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HabitRowCard extends StatelessWidget {
  const _HabitRowCard({
    required this.habit,
    required this.visibleDays,
    required this.logsByDate,
    required this.allLogs,
    required this.today,
    required this.onOpenDetail,
    required this.onToggleDay,
    required this.onLongPressDay,
  });

  final Habit habit;
  final List<DateTime> visibleDays;
  final Map<String, HabitLog> logsByDate;
  final List<HabitLog> allLogs;
  final DateTime today;
  final VoidCallback onOpenDetail;
  final ValueChanged<DateTime> onToggleDay;
  final ValueChanged<DateTime> onLongPressDay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final stats = StreakEngine.computeStats(habit, allLogs, today: today);
    final accent = AppTokens.parseHex(habit.colorHex);

    return BeaverCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(4),
              onTap: onOpenDetail,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        habit.name,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                    if (stats.activeStreak > 0) ...[
                      const SizedBox(width: 6),
                      Tooltip(
                        message: habit.scheduleType == ScheduleType.timesPerWeek
                            ? '${stats.activeStreak}-week streak'
                            : '${stats.activeStreak}-day streak',
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(3),
                          ),
                          child: Text(
                            '${stats.activeStreak}',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w500,
                              color: accent,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          for (final day in visibleDays)
            _DayToggleCell(
              day: day,
              status: StreakEngine.effectiveStatus(
                habit,
                day,
                logsByDate,
                today: today,
              ),
              note: logsByDate[LocalDate.format(day)]?.note ?? '',
              accent: accent,
              onTap: () => onToggleDay(day),
              onLongPress: () => onLongPressDay(day),
            ),
        ],
      ),
    );
  }
}

class _DayToggleCell extends StatelessWidget {
  const _DayToggleCell({
    required this.day,
    required this.status,
    required this.note,
    required this.accent,
    required this.onTap,
    required this.onLongPress,
  });

  final DateTime day;
  final EffectiveDayStatus status;
  final String note;
  final Color accent;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final stateLabel = switch (status) {
      EffectiveDayStatus.done => 'check',
      EffectiveDayStatus.skip => 'skip',
      EffectiveDayStatus.notDue => 'not due',
      EffectiveDayStatus.missed || EffectiveDayStatus.pending => 'close',
    };
    final tooltipText = note.isNotEmpty
        ? '${LocalDate.format(day)}: $note'
        : '${LocalDate.format(day)} ($stateLabel)';

    return Semantics(
      container: true,
      button: true,
      excludeSemantics: true,
      label: '${LocalDate.format(day)} $stateLabel',
      onTap: onTap,
      onLongPress: onLongPress,
      child: Tooltip(
        message: tooltipText,
        waitDuration: const Duration(milliseconds: 500),
        child: GestureDetector(
          onSecondaryTap: onLongPress,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            onLongPress: onLongPress,
            child: SizedBox(
              width: 40,
              height: 40,
              child: Center(
                child: StatusGlyph(
                  status: status,
                  size: 20,
                  accentColor: accent,
                  hasNote: note.isNotEmpty,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
