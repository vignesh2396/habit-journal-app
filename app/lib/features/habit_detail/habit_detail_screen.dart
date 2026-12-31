import 'package:fl_chart/fl_chart.dart';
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

/// Habit Detail page mirroring the clean vertical card stack studied in
/// `capture/routes/demo-habits-*/`:
/// 1. Interactive Month Calendar (`< December > < 2026 >`)
/// 2. Last 3 Months day-numbered heatmap grid
/// 3. Last Year line chart (`fl_chart`)
/// 4. Notes timeline card
/// 5. Overflow actions footer (`...`)
class HabitDetailScreen extends ConsumerStatefulWidget {
  const HabitDetailScreen({super.key, required this.habitId});

  final String habitId;

  @override
  ConsumerState<HabitDetailScreen> createState() => _HabitDetailScreenState();
}

class _HabitDetailScreenState extends ConsumerState<HabitDetailScreen> {
  late int _year;
  late int _month;

  @override
  void initState() {
    super.initState();
    final today = LocalDate.today();
    _year = today.year;
    _month = today.month;
  }

  void _stepMonth(int delta) {
    final next = DateTime(_year, _month + delta, 1);
    setState(() {
      _year = next.year;
      _month = next.month;
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(appControllerProvider);
    final controller = ref.read(appControllerProvider.notifier);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final habit = state.findHabitByIdOrPrefix(widget.habitId);

    if (!state.isReady) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (habit == null) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Habit not found'),
              const SizedBox(height: 12),
              TextButton(
                onPressed: () => context.go('/today'),
                child: const Text('Back to Habits'),
              ),
            ],
          ),
        ),
      );
    }

    final today = LocalDate.today();
    final logsByDate = state.logsForHabit(habit.id);
    final notes = logsByDate.values
        .where((l) => !l.isDeleted && l.note.trim().isNotEmpty)
        .toList()
      ..sort((a, b) => b.logDate.compareTo(a.logDate));

    final monthlySeries = StreakEngine.monthlySeries(
      [habit],
      state.logs,
      months: 13,
      today: today,
    );

    Future<void> editHabit() async {
      final res = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (_) => HabitEditorDialog(existing: habit),
      );
      if (res != null) {
        await controller.updateHabit(
          habit.copyWith(
            name: res['name'] as String,
            description: res['description'] as String,
            colorHex: res['colorHex'] as String,
            scheduleType: res['scheduleType'] as ScheduleType,
            scheduleDays: res['scheduleDays'] as List<int>,
            targetPerWeek: res['targetPerWeek'] as int,
            reminderTime: res['reminderTime'] as String?,
            clearReminderTime: res['reminderTime'] == null,
          ),
        );
      }
    }

    Future<void> openNoteForDate(String dateKey) async {
      final existing = logsByDate[dateKey];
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

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          child: Center(
            child: ConstrainedBox(
              constraints:
                  const BoxConstraints(maxWidth: AppTokens.detailMaxWidth),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Header: Habit Name + Edit pencil + Menu
                  Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(4),
                          onTap: () => context.go('/today'),
                          child: Text(
                            habit.name,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.headlineSmall,
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 32,
                        height: 32,
                        child: IconButton(
                          padding: EdgeInsets.zero,
                          tooltip: 'Edit habit',
                          icon: const Icon(Icons.edit, size: 19),
                          onPressed: editHabit,
                        ),
                      ),
                      const SizedBox(width: 4),
                      const HeaderMenuButton(),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Card 1: Month Calendar
                  BeaverCard(
                    padding: const EdgeInsets.fromLTRB(12, 16, 12, 18),
                    child: _MonthCalendar(
                      year: _year,
                      month: _month,
                      today: today,
                      habit: habit,
                      logsByDate: logsByDate,
                      onPrevMonth: () => _stepMonth(-1),
                      onNextMonth: () => _stepMonth(1),
                      onPrevYear: () => setState(() => _year--),
                      onNextYear: () => setState(() => _year++),
                      onTapDay: (dateKey) =>
                          controller.toggleDone(habit.id, dateKey),
                      onLongPressDay: openNoteForDate,
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Card 2: Last 3 Months heatmap
                  BeaverCard(
                    padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
                    child: Column(
                      children: [
                        Text(
                          'Last 3 Months',
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 12),
                        _ThreeMonthHeatmap(
                          today: today,
                          logsByDate: logsByDate,
                          onTapDay: (dateKey) =>
                              controller.toggleDone(habit.id, dateKey),
                          onLongPressDay: openNoteForDate,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Card 3: Last Year chart
                  BeaverCard(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                    child: Column(
                      children: [
                        Text(
                          'Last Year',
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          height: 150,
                          child: _LastYearLineChart(
                            points: monthlySeries,
                            isDark: isDark,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Card 4: Notes timeline
                  BeaverCard(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: Text(
                            'Notes',
                            style: theme.textTheme.titleMedium,
                          ),
                        ),
                        if (notes.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          for (final n in notes)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(4),
                                onTap: () => openNoteForDate(n.logDate),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      margin: const EdgeInsets.only(top: 5),
                                      width: 8,
                                      height: 8,
                                      decoration: BoxDecoration(
                                        color: n.status == LogStatus.skip
                                            ? AppTokens.skipAmber
                                            : AppTokens.chartBlue,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            n.logDate,
                                            style: theme.textTheme.bodySmall,
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            n.note,
                                            style: theme.textTheme.bodyMedium,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Card 5: Footer actions (`...`)
                  Semantics(
                    container: true,
                    button: true,
                    excludeSemantics: true,
                    label: 'more_horiz actions',
                    child: BeaverCard(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      onTap: () => showModalBottomSheet<void>(
                        context: context,
                        builder: (ctx) => SafeArea(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ListTile(
                                leading: const Icon(Icons.note_add_outlined),
                                title: const Text('Add note for today'),
                                onTap: () {
                                  Navigator.of(ctx).pop();
                                  openNoteForDate(LocalDate.format(today));
                                },
                              ),
                              ListTile(
                                leading: const Icon(Icons.edit_outlined),
                                title: const Text('Edit habit'),
                                onTap: () {
                                  Navigator.of(ctx).pop();
                                  editHabit();
                                },
                              ),
                              ListTile(
                                leading: Icon(
                                  habit.isArchived
                                      ? Icons.unarchive_outlined
                                      : Icons.archive_outlined,
                                ),
                                title: Text(
                                  habit.isArchived
                                      ? 'Restore habit'
                                      : 'Archive habit',
                                ),
                                onTap: () async {
                                  Navigator.of(ctx).pop();
                                  await controller.archiveHabit(
                                    habit.id,
                                    archive: !habit.isArchived,
                                  );
                                },
                              ),
                              ListTile(
                                leading: const Icon(
                                  Icons.delete_outline,
                                  color: AppTokens.dangerRed,
                                ),
                                title: const Text(
                                  'Delete habit',
                                  style: TextStyle(color: AppTokens.dangerRed),
                                ),
                                onTap: () async {
                                  Navigator.of(ctx).pop();
                                  await controller.deleteHabit(habit.id);
                                  if (context.mounted) context.go('/today');
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                      child: const Center(
                        child: Icon(Icons.more_horiz, size: 22),
                      ),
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

class _MonthCalendar extends StatelessWidget {
  const _MonthCalendar({
    required this.year,
    required this.month,
    required this.today,
    required this.habit,
    required this.logsByDate,
    required this.onPrevMonth,
    required this.onNextMonth,
    required this.onPrevYear,
    required this.onNextYear,
    required this.onTapDay,
    required this.onLongPressDay,
  });

  final int year;
  final int month;
  final DateTime today;
  final Habit habit;
  final Map<String, HabitLog> logsByDate;
  final VoidCallback onPrevMonth;
  final VoidCallback onNextMonth;
  final VoidCallback onPrevYear;
  final VoidCallback onNextYear;
  final ValueChanged<String> onTapDay;
  final ValueChanged<String> onLongPressDay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final todayKey = LocalDate.format(today);
    final firstDay = DateTime(year, month, 1);
    final leadingBlanks = firstDay.weekday - DateTime.monday;
    final daysInMonth = LocalDate.daysInMonth(year, month);
    final cells = <int?>[
      ...List<int?>.filled(leadingBlanks, null),
      for (var d = 1; d <= daysInMonth; d++) d,
    ];
    while (cells.length % 7 != 0) {
      cells.add(null);
    }

    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

    return Column(
      children: [
        // Month & year steppers row
        Row(
          children: [
            _NavIconButton(
              icon: Icons.chevron_left,
              label: 'chevron_left previous month',
              onTap: onPrevMonth,
            ),
            Expanded(
              child: Center(
                child: Text(
                  LocalDate.fullMonth(month),
                  style: theme.textTheme.bodyMedium?.copyWith(fontSize: 15),
                ),
              ),
            ),
            _NavIconButton(
              icon: Icons.chevron_right,
              label: 'chevron_right next month',
              onTap: onNextMonth,
            ),
            const SizedBox(width: 4),
            _NavIconButton(
              icon: Icons.chevron_left,
              label: 'chevron_left previous year',
              onTap: onPrevYear,
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Text(
                '$year',
                style: theme.textTheme.bodyMedium?.copyWith(fontSize: 15),
              ),
            ),
            _NavIconButton(
              icon: Icons.chevron_right,
              label: 'chevron_right next year',
              onTap: onNextYear,
            ),
          ],
        ),
        const SizedBox(height: 12),
        // Weekday headers
        Row(
          children: [
            for (final w in weekdays)
              Expanded(
                child: Center(
                  child: Text(
                    w,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: isDark
                          ? AppTokens.darkTextSecondary
                          : AppTokens.lightIconMuted,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        for (var r = 0; r < cells.length; r += 7)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                for (var c = 0; c < 7; c++)
                  Expanded(
                    child: _buildDayCell(
                      context,
                      cells[r + c],
                      todayKey,
                      isDark,
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildDayCell(
    BuildContext context,
    int? dayNum,
    String todayKey,
    bool isDark,
  ) {
    if (dayNum == null) return const SizedBox(height: 30);
    final dateKey = LocalDate.format(DateTime(year, month, dayNum));
    final log = logsByDate[dateKey];
    final isDone = log != null && !log.isDeleted && log.status == LogStatus.done;
    final isSkip = log != null && !log.isDeleted && log.status == LogStatus.skip;
    final isToday = dateKey == todayKey;

    BoxDecoration? decoration;
    Color textColor = isDark ? AppTokens.darkText : AppTokens.lightText;
    if (isDone) {
      decoration = const BoxDecoration(
        color: AppTokens.chartBlue,
        shape: BoxShape.circle,
      );
      textColor = Colors.white;
    } else if (isSkip) {
      decoration = BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: AppTokens.skipAmber, width: 1.5),
      );
    } else if (isToday) {
      decoration = BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: isDark ? AppTokens.darkTextSecondary : AppTokens.lightIconMuted,
          width: 1,
        ),
      );
    }

    return GestureDetector(
      onTap: () => onTapDay(dateKey),
      onLongPress: () => onLongPressDay(dateKey),
      onSecondaryTap: () => onLongPressDay(dateKey),
      child: Center(
        child: Container(
          width: 30,
          height: 30,
          decoration: decoration,
          alignment: Alignment.center,
          child: Text(
            '$dayNum',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w400,
              color: textColor,
            ),
          ),
        ),
      ),
    );
  }
}

class _NavIconButton extends StatelessWidget {
  const _NavIconButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      excludeSemantics: true,
      label: label,
      onTap: onTap,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Icon(icon, size: 18),
        ),
      ),
    );
  }
}

/// 15-week × 7-day heatmap matching Beaver's "Last 3 Months" day-numbered tiles.
class _ThreeMonthHeatmap extends StatelessWidget {
  const _ThreeMonthHeatmap({
    required this.today,
    required this.logsByDate,
    required this.onTapDay,
    required this.onLongPressDay,
  });

  final DateTime today;
  final Map<String, HabitLog> logsByDate;
  final ValueChanged<String> onTapDay;
  final ValueChanged<String> onLongPressDay;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final emptyBg = isDark ? AppTokens.darkTileEmpty : AppTokens.lightTileEmpty;
    final emptyText =
        isDark ? AppTokens.darkTileEmptyText : AppTokens.lightTileEmptyText;
    final labelColor =
        isDark ? AppTokens.darkTextSecondary : AppTokens.lightTextMuted;

    const totalWeeks = 15;
    final endWeekStart = LocalDate.startOfIsoWeek(today);
    final startMonday = LocalDate.addDays(endWeekStart, -(totalWeeks - 1) * 7);

    // Month headers across columns
    final monthLabels = <int, String>{};
    int? prevMonth;
    for (var w = 0; w < totalWeeks; w++) {
      final colDate = LocalDate.addDays(startMonday, w * 7);
      if (prevMonth == null) {
        monthLabels[w] = '${LocalDate.shortMonth(colDate.month)} ${colDate.year}';
        prevMonth = colDate.month;
      } else if (colDate.month != prevMonth) {
        monthLabels[w] = LocalDate.shortMonth(colDate.month);
        prevMonth = colDate.month;
      }
    }

    const dayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 2.0;
        const labelColW = 28.0;
        final available = constraints.maxWidth - labelColW - (totalWeeks - 1) * gap;
        final cellSize = (available / totalWeeks).clamp(14.0, 20.0);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Month label row
            SizedBox(
              height: 16,
              width: totalWeeks * (cellSize + gap),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  for (final entry in monthLabels.entries)
                    Positioned(
                      left: entry.key * (cellSize + gap),
                      top: 0,
                      child: Text(
                        entry.value,
                        style: TextStyle(fontSize: 9.5, color: labelColor),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 2),
            // Grid rows (Mon..Sun)
            for (var weekdayIdx = 0; weekdayIdx < 7; weekdayIdx++)
              Padding(
                padding: EdgeInsets.only(bottom: weekdayIdx == 6 ? 0 : gap),
                child: Row(
                  children: [
                    for (var w = 0; w < totalWeeks; w++) ...[
                      if (w > 0) const SizedBox(width: gap),
                      _buildTile(
                        LocalDate.addDays(startMonday, w * 7 + weekdayIdx),
                        cellSize,
                        emptyBg,
                        emptyText,
                      ),
                    ],
                    const SizedBox(width: 6),
                    SizedBox(
                      width: labelColW - 6,
                      child: Text(
                        dayNames[weekdayIdx],
                        style: TextStyle(fontSize: 9.5, color: labelColor),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildTile(
    DateTime date,
    double size,
    Color emptyBg,
    Color emptyText,
  ) {
    final key = LocalDate.format(date);
    final log = logsByDate[key];
    final isDone = log != null && !log.isDeleted && log.status == LogStatus.done;
    final isSkip = log != null && !log.isDeleted && log.status == LogStatus.skip;
    final isFuture = date.isAfter(today);

    final bg = isDone
        ? AppTokens.chartBlue
        : isSkip
            ? AppTokens.skipAmber.withValues(alpha: 0.75)
            : emptyBg;
    final fg = isDone
        ? Colors.white
        : isFuture
            ? emptyText.withValues(alpha: 0.45)
            : emptyText;

    return Tooltip(
      message: key,
      waitDuration: const Duration(milliseconds: 400),
      child: GestureDetector(
        onTap: isFuture ? null : () => onTapDay(key),
        onLongPress: isFuture ? null : () => onLongPressDay(key),
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(AppTokens.tileRadius),
          ),
          alignment: Alignment.center,
          child: Text(
            '${date.day}',
            style: TextStyle(
              fontSize: 8.5,
              fontWeight: FontWeight.w400,
              color: fg,
              height: 1.0,
            ),
          ),
        ),
      ),
    );
  }
}

/// Last Year line chart mirroring Beaver's crisp horizontal gridlines,
/// right-side axis labels, and `#5898D4` hollow-circle markers.
class _LastYearLineChart extends StatelessWidget {
  const _LastYearLineChart({
    required this.points,
    required this.isDark,
  });

  final List<CompletionPoint> points;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final labelColor =
        isDark ? AppTokens.darkTextSecondary : AppTokens.lightTextMuted;
    final gridColor = isDark
        ? Colors.white.withValues(alpha: 0.25)
        : const Color(0xFF444444);

    final maxDone = points.fold<int>(0, (m, p) => p.done > m ? p.done : m);
    final maxY = maxDone <= 1 ? 1.0 : (maxDone + 1).toDouble();
    final interval = maxY <= 1 ? 0.2 : (maxY / 5).ceilToDouble();

    return LineChart(
      LineChartData(
        minY: 0,
        maxY: maxY,
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: interval,
          getDrawingHorizontalLine: (_) => FlLine(
            color: gridColor,
            strokeWidth: 0.9,
          ),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 28,
              interval: interval,
              getTitlesWidget: (val, _) {
                final text = val == val.roundToDouble()
                    ? '${val.toInt()}'
                    : val.toStringAsFixed(1);
                return Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Text(
                    text,
                    style: TextStyle(fontSize: 10.5, color: labelColor),
                  ),
                );
              },
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 22,
              interval: 2,
              getTitlesWidget: (val, _) {
                final idx = val.toInt();
                if (idx < 0 || idx >= points.length) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    points[idx].label,
                    style: TextStyle(fontSize: 10.5, color: labelColor),
                  ),
                );
              },
            ),
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: [
              for (var i = 0; i < points.length; i++)
                FlSpot(i.toDouble(), points[i].done.toDouble()),
            ],
            isCurved: false,
            color: AppTokens.chartBlue,
            barWidth: 1.8,
            dotData: FlDotData(
              show: true,
              getDotPainter: (spot, percent, bar, index) => FlDotCirclePainter(
                radius: 3.2,
                color: isDark ? AppTokens.darkSurface : Colors.white,
                strokeWidth: 1.8,
                strokeColor: AppTokens.chartBlue,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
