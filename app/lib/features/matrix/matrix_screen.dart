import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/state/app_controller.dart';
import '../../domain/dates.dart';
import '../../domain/models/domain_models.dart';
import '../../domain/streak_engine.dart';
import '../shared/menu_button.dart';
import '../shared/status_glyphs.dart';

enum _MatrixMode { month, yearHeatmap }

/// Excel-style scrollable Habit × Day Matrix with frozen habit name column,
/// keyboard arrow/Space navigation on web, single-tap toggle, and Year Heatmap view.
class MatrixScreen extends ConsumerStatefulWidget {
  const MatrixScreen({super.key});

  @override
  ConsumerState<MatrixScreen> createState() => _MatrixScreenState();
}

class _MatrixScreenState extends ConsumerState<MatrixScreen> {
  _MatrixMode _mode = _MatrixMode.month;
  late int _year;
  late int _month;
  int _focusedRow = 0;
  int _focusedCol = 0;
  final FocusNode _gridFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    final today = LocalDate.today();
    _year = today.year;
    _month = today.month;
    _focusedCol = today.day - 1;
  }

  @override
  void dispose() {
    _gridFocus.dispose();
    super.dispose();
  }

  void _stepMonth(int delta) {
    final next = DateTime(_year, _month + delta, 1);
    setState(() {
      _year = next.year;
      _month = next.month;
      _focusedCol = _focusedCol.clamp(0, LocalDate.daysInMonth(_year, _month) - 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(appControllerProvider);
    final controller = ref.read(appControllerProvider.notifier);
    final theme = Theme.of(context);
    final isWide = MediaQuery.sizeOf(context).width >= AppTokens.navRailBreakpoint;
    final habits = state.allVisibleHabits;
    final daysInMonth = LocalDate.daysInMonth(_year, _month);
    final today = LocalDate.today();

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header bar
              Row(
                children: [
                  Text('Matrix', style: theme.textTheme.headlineSmall),
                  const SizedBox(width: 16),
                  SegmentedButton<_MatrixMode>(
                    segments: const [
                      ButtonSegment(
                        value: _MatrixMode.month,
                        label: Text('Month'),
                        icon: Icon(Icons.grid_on, size: 16),
                      ),
                      ButtonSegment(
                        value: _MatrixMode.yearHeatmap,
                        label: Text('Year'),
                        icon: Icon(Icons.calendar_view_month, size: 16),
                      ),
                    ],
                    selected: {_mode},
                    onSelectionChanged: (s) => setState(() => _mode = s.first),
                  ),
                  const Spacer(),
                  if (_mode == _MatrixMode.month) ...[
                    IconButton(
                      tooltip: 'Previous month',
                      icon: const Icon(Icons.chevron_left),
                      onPressed: () => _stepMonth(-1),
                    ),
                    Text(
                      '${LocalDate.shortMonth(_month)} $_year',
                      style: theme.textTheme.bodyMedium,
                    ),
                    IconButton(
                      tooltip: 'Next month',
                      icon: const Icon(Icons.chevron_right),
                      onPressed: () => _stepMonth(1),
                    ),
                  ] else ...[
                    IconButton(
                      tooltip: 'Previous year',
                      icon: const Icon(Icons.chevron_left),
                      onPressed: () => setState(() => _year--),
                    ),
                    Text('$_year', style: theme.textTheme.bodyMedium),
                    IconButton(
                      tooltip: 'Next year',
                      icon: const Icon(Icons.chevron_right),
                      onPressed: () => setState(() => _year++),
                    ),
                  ],
                  if (isWide)
                    IconButton(
                      tooltip: state.showJournalSplitPane
                          ? 'Hide journal pane'
                          : 'Open journal pane',
                      icon: Icon(
                        state.showJournalSplitPane
                            ? Icons.vertical_split
                            : Icons.edit_note_outlined,
                        size: 20,
                      ),
                      onPressed: controller.toggleJournalSplitPane,
                    ),
                  const HeaderMenuButton(),
                ],
              ),
              const SizedBox(height: 12),

              // Legend hint
              Wrap(
                spacing: 14,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _legendDot(context, AppTokens.primaryBlue, 'Done'),
                  _legendDot(context, AppTokens.skipAmber, 'Skip / Rest'),
                  _legendDot(context, AppTokens.lightIconMuted, 'Missed / Empty'),
                  if (_mode == _MatrixMode.month)
                    Text(
                      'Keyboard: arrows move · Space toggles · Enter opens note',
                      style: theme.textTheme.bodySmall,
                    ),
                ],
              ),
              const SizedBox(height: 10),

              Expanded(
                child: habits.isEmpty
                    ? Center(
                        child: Text(
                          'Add habits on Today to populate the matrix.',
                          style: theme.textTheme.bodyMedium,
                        ),
                      )
                    : _mode == _MatrixMode.month
                        ? _buildMonthMatrix(
                            context,
                            habits,
                            state,
                            controller,
                            daysInMonth,
                            today,
                          )
                        : _buildYearHeatmapList(
                            context,
                            habits,
                            state,
                            controller,
                            today,
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _legendDot(BuildContext context, Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
        ),
        const SizedBox(width: 5),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }

  Widget _buildMonthMatrix(
    BuildContext context,
    List<Habit> habits,
    AppState state,
    AppController controller,
    int daysInMonth,
    DateTime today,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final todayKey = LocalDate.format(today);
    const frozenW = 148.0;
    const cellW = 34.0;
    const rowH = 40.0;

    return Focus(
      focusNode: _gridFocus,
      autofocus: false,
      onKeyEvent: (_, event) {
        if (event is! KeyDownEvent) return KeyEventResult.ignored;
        final key = event.logicalKey;
        if (key == LogicalKeyboardKey.arrowRight) {
          setState(() => _focusedCol = (_focusedCol + 1).clamp(0, daysInMonth - 1));
          return KeyEventResult.handled;
        }
        if (key == LogicalKeyboardKey.arrowLeft) {
          setState(() => _focusedCol = (_focusedCol - 1).clamp(0, daysInMonth - 1));
          return KeyEventResult.handled;
        }
        if (key == LogicalKeyboardKey.arrowDown) {
          setState(() => _focusedRow = (_focusedRow + 1).clamp(0, habits.length - 1));
          return KeyEventResult.handled;
        }
        if (key == LogicalKeyboardKey.arrowUp) {
          setState(() => _focusedRow = (_focusedRow - 1).clamp(0, habits.length - 1));
          return KeyEventResult.handled;
        }
        if (key == LogicalKeyboardKey.space) {
          final h = habits[_focusedRow.clamp(0, habits.length - 1)];
          final dKey = LocalDate.format(DateTime(_year, _month, _focusedCol + 1));
          controller.cycleLogStatus(h.id, dKey);
          return KeyEventResult.handled;
        }
        if (key == LogicalKeyboardKey.enter) {
          final h = habits[_focusedRow.clamp(0, habits.length - 1)];
          final dKey = LocalDate.format(DateTime(_year, _month, _focusedCol + 1));
          _openNoteDialog(context, state, controller, h, dKey);
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: BeaverCard(
        padding: EdgeInsets.zero,
        child: SingleChildScrollView(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Frozen habit name column
              SizedBox(
                width: frozenW,
                child: Column(
                  children: [
                    Container(
                      height: 44,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      alignment: Alignment.centerLeft,
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(color: theme.dividerColor),
                          right: BorderSide(color: theme.dividerColor),
                        ),
                      ),
                      child: Text(
                        'Habit',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    for (var r = 0; r < habits.length; r++)
                      InkWell(
                        onTap: () => context.go('/habit/${habits[r].id}'),
                        child: Container(
                          height: rowH,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          alignment: Alignment.centerLeft,
                          decoration: BoxDecoration(
                            border: Border(
                              bottom: BorderSide(color: theme.dividerColor),
                              right: BorderSide(color: theme.dividerColor),
                            ),
                          ),
                          child: Text(
                            habits[r].name,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: habits[r].isArchived
                                  ? theme.colorScheme.onSurfaceVariant
                                  : null,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),

              // Horizontally scrollable days area
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Header row
                      Row(
                        children: [
                          for (var day = 1; day <= daysInMonth; day++)
                            _headerCell(theme, day, todayKey),
                        ],
                      ),
                      // Habit data rows
                      for (var r = 0; r < habits.length; r++)
                        Row(
                          children: [
                            for (var day = 1; day <= daysInMonth; day++)
                              _matrixDataCell(
                                context,
                                state,
                                controller,
                                habits[r],
                                r,
                                day,
                                today,
                                isDark,
                                cellW,
                                rowH,
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _headerCell(ThemeData theme, int day, String todayKey) {
    final dt = DateTime(_year, _month, day);
    final isToday = LocalDate.format(dt) == todayKey;
    return Container(
      width: 34,
      height: 44,
      decoration: BoxDecoration(
        color: isToday ? theme.colorScheme.primary.withValues(alpha: 0.08) : null,
        border: Border(
          bottom: BorderSide(color: theme.dividerColor),
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            LocalDate.shortWeekday(dt.weekday).substring(0, 1),
            style: TextStyle(
              fontSize: 10,
              color: isToday
                  ? theme.colorScheme.primary
                  : theme.colorScheme.onSurfaceVariant,
            ),
          ),
          Text(
            '$day',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: isToday ? FontWeight.w700 : FontWeight.w500,
              color: isToday
                  ? theme.colorScheme.primary
                  : theme.colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }

  Widget _matrixDataCell(
    BuildContext context,
    AppState state,
    AppController controller,
    Habit habit,
    int rowIdx,
    int day,
    DateTime today,
    bool isDark,
    double cellW,
    double rowH,
  ) {
    final theme = Theme.of(context);
    final date = DateTime(_year, _month, day);
    final key = LocalDate.format(date);
    final logsByDate = state.logsForHabit(habit.id);
    final status = StreakEngine.effectiveStatus(habit, date, logsByDate, today: today);
    final note = logsByDate[key]?.note ?? '';
    final isFocused = rowIdx == _focusedRow && (day - 1) == _focusedCol;
    final accent = AppTokens.parseHex(habit.colorHex);

    return GestureDetector(
      onSecondaryTap: () => _openNoteDialog(context, state, controller, habit, key),
      child: InkWell(
        onTap: () {
          setState(() {
            _focusedRow = rowIdx;
            _focusedCol = day - 1;
          });
          _gridFocus.requestFocus();
          controller.toggleDone(habit.id, key);
        },
        onLongPress: () => _openNoteDialog(context, state, controller, habit, key),
        child: Container(
          width: cellW,
          height: rowH,
          decoration: BoxDecoration(
            color: status == EffectiveDayStatus.done
                ? accent.withValues(alpha: isDark ? 0.22 : 0.12)
                : status == EffectiveDayStatus.skip
                    ? AppTokens.skipAmber.withValues(alpha: 0.12)
                    : null,
            border: Border(
              bottom: BorderSide(color: theme.dividerColor),
              right: BorderSide(color: theme.dividerColor.withValues(alpha: 0.5)),
              top: isFocused
                  ? BorderSide(color: theme.colorScheme.primary, width: 1.5)
                  : BorderSide.none,
              left: isFocused
                  ? BorderSide(color: theme.colorScheme.primary, width: 1.5)
                  : BorderSide.none,
            ),
          ),
          alignment: Alignment.center,
          child: StatusGlyph(
            status: status,
            size: 16,
            accentColor: accent,
            hasNote: note.isNotEmpty,
          ),
        ),
      ),
    );
  }

  Future<void> _openNoteDialog(
    BuildContext context,
    AppState state,
    AppController controller,
    Habit habit,
    String dateKey,
  ) async {
    final existing = state.logsForHabit(habit.id)[dateKey];
    final res = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => LogCellDialog(
        habitName: habit.name,
        dateKey: dateKey,
        initialStatus: existing?.status ?? LogStatus.done,
        initialNote: existing?.note ?? '',
      ),
    );
    if (res != null) {
      await controller.setLog(
        habitId: habit.id,
        dateKey: dateKey,
        status: res['status'] as LogStatus,
        note: res['note'] as String,
      );
    }
  }

  Widget _buildYearHeatmapList(
    BuildContext context,
    List<Habit> habits,
    AppState state,
    AppController controller,
    DateTime today,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final emptyBg = isDark ? AppTokens.darkTileEmpty : AppTokens.lightTileEmpty;
    final jan1 = DateTime(_year, 1, 1);
    final startMonday = LocalDate.startOfIsoWeek(jan1);
    const weeks = 53;

    return ListView.separated(
      itemCount: habits.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, idx) {
        final h = habits[idx];
        final accent = AppTokens.parseHex(h.colorHex);
        final logsByDate = state.logsForHabit(h.id);
        final stats = StreakEngine.computeStats(
          h,
          state.logs,
          rangeStart: DateTime(_year, 1, 1),
          rangeEnd: DateTime(_year, 12, 31),
          today: today,
        );

        return BeaverCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  InkWell(
                    onTap: () => context.go('/habit/${h.id}'),
                    child: Text(
                      h.name,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${stats.doneCount} done · ${stats.completionRate == null ? '—' : '${(stats.completionRate! * 100).round()}%'}',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        for (var w = 0; w < weeks; w++)
                          Padding(
                            padding: const EdgeInsets.only(right: 2),
                            child: Column(
                              children: [
                                for (var d = 0; d < 7; d++)
                                  _yearTile(
                                    LocalDate.addDays(startMonday, w * 7 + d),
                                    logsByDate,
                                    accent,
                                    emptyBg,
                                    controller,
                                    h.id,
                                  ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _yearTile(
    DateTime date,
    Map<String, HabitLog> logsByDate,
    Color accent,
    Color emptyBg,
    AppController controller,
    String habitId,
  ) {
    final inYear = date.year == _year;
    final key = LocalDate.format(date);
    final log = logsByDate[key];
    Color bg;
    if (!inYear) {
      bg = Colors.transparent;
    } else if (log != null && !log.isDeleted && log.status == LogStatus.done) {
      bg = accent;
    } else if (log != null && !log.isDeleted && log.status == LogStatus.skip) {
      bg = AppTokens.skipAmber.withValues(alpha: 0.75);
    } else {
      bg = emptyBg;
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Tooltip(
        message: inYear ? key : '',
        waitDuration: const Duration(milliseconds: 500),
        child: GestureDetector(
          onTap: inYear ? () => controller.toggleDone(habitId, key) : null,
          child: Container(
            width: 11,
            height: 11,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
      ),
    );
  }
}
