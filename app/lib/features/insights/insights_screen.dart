import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/state/app_controller.dart';
import '../../domain/dates.dart';
import '../../domain/streak_engine.dart';
import '../shared/menu_button.dart';

enum _RangePreset { days30, days90, year }

/// Insights screen with:
/// - KPI summary cards (active streak, longest streak, completion %, journal count)
/// - Completion rate over time line chart (`fl_chart`)
/// - Day-of-week breakdown bar chart (`fl_chart`)
/// - Excel-style sortable summary table per habit
class InsightsScreen extends ConsumerStatefulWidget {
  const InsightsScreen({super.key});

  @override
  ConsumerState<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends ConsumerState<InsightsScreen> {
  _RangePreset _range = _RangePreset.days30;
  int _sortColumnIndex = 5; // Completion %
  bool _sortAscending = false;

  int get _rangeDays => switch (_range) {
        _RangePreset.days30 => 30,
        _RangePreset.days90 => 90,
        _RangePreset.year => 365,
      };

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(appControllerProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final today = LocalDate.today();
    final rangeStart = LocalDate.addDays(today, -(_rangeDays - 1));
    final habits = state.allVisibleHabits;

    final statsList = habits
        .map((h) => StreakEngine.computeStats(
              h,
              state.logs,
              rangeStart: rangeStart,
              rangeEnd: today,
              today: today,
            ))
        .toList();

    statsList.sort((a, b) {
      int cmp;
      switch (_sortColumnIndex) {
        case 0:
          cmp = a.habitName.compareTo(b.habitName);
        case 1:
          cmp = a.dueDays.compareTo(b.dueDays);
        case 2:
          cmp = a.doneCount.compareTo(b.doneCount);
        case 3:
          cmp = a.skippedCount.compareTo(b.skippedCount);
        case 4:
          cmp = a.missedCount.compareTo(b.missedCount);
        case 5:
          cmp = (a.completionRate ?? -1).compareTo(b.completionRate ?? -1);
        case 6:
          cmp = a.activeStreak.compareTo(b.activeStreak);
        default:
          cmp = a.longestStreak.compareTo(b.longestStreak);
      }
      return _sortAscending ? cmp : -cmp;
    });

    final totalDone = statsList.fold<int>(0, (s, e) => s + e.doneCount);
    final totalMissed = statsList.fold<int>(0, (s, e) => s + e.missedCount);
    final overallDenom = totalDone + totalMissed;
    final overallRate = overallDenom == 0 ? null : totalDone / overallDenom;
    final bestActive =
        statsList.fold<int>(0, (m, e) => e.activeStreak > m ? e.activeStreak : m);
    final bestLongest =
        statsList.fold<int>(0, (m, e) => e.longestStreak > m ? e.longestStreak : m);
    final journalCount =
        state.journalEntries.where((j) => !j.isDeleted && !j.isEmpty).length;

    final dailyPoints = _range == _RangePreset.year
        ? StreakEngine.monthlySeries(habits, state.logs, months: 12, today: today)
        : StreakEngine.dailySeries(habits, state.logs, days: _rangeDays, today: today);
    final weekdayPoints = StreakEngine.weekdayBreakdown(
      habits,
      state.logs,
      days: _rangeDays,
      today: today,
    );

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Text('Insights', style: theme.textTheme.headlineSmall),
                      const Spacer(),
                      SegmentedButton<_RangePreset>(
                        style: const ButtonStyle(
                          visualDensity: VisualDensity.compact,
                        ),
                        segments: const [
                          ButtonSegment(value: _RangePreset.days30, label: Text('30d')),
                          ButtonSegment(value: _RangePreset.days90, label: Text('90d')),
                          ButtonSegment(value: _RangePreset.year, label: Text('1y')),
                        ],
                        selected: {_range},
                        onSelectionChanged: (s) => setState(() => _range = s.first),
                      ),
                      const SizedBox(width: 8),
                      const HeaderMenuButton(),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // KPI cards
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final cols = constraints.maxWidth >= 600 ? 4 : 2;
                      final width =
                          (constraints.maxWidth - (cols - 1) * 10) / cols;
                      return Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          _kpiCard(
                            theme,
                            width,
                            'Completion',
                            overallRate == null
                                ? '—'
                                : '${(overallRate * 100).toStringAsFixed(1)}%',
                          ),
                          _kpiCard(theme, width, 'Best Active Streak', '$bestActive'),
                          _kpiCard(theme, width, 'Longest Streak', '$bestLongest'),
                          _kpiCard(theme, width, 'Journal Entries', '$journalCount'),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 12),

                  // Completion rate over time line chart
                  BeaverCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _range == _RangePreset.year
                              ? 'Monthly Completion Rate'
                              : 'Completion Rate Over Time',
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          height: 190,
                          child: LineChart(
                            LineChartData(
                              minY: 0,
                              maxY: 100,
                              gridData: FlGridData(
                                show: true,
                                drawVerticalLine: false,
                                horizontalInterval: 25,
                                getDrawingHorizontalLine: (_) => FlLine(
                                  color: theme.dividerColor,
                                  strokeWidth: 1,
                                ),
                              ),
                              borderData: FlBorderData(show: false),
                              titlesData: FlTitlesData(
                                topTitles: const AxisTitles(
                                  sideTitles: SideTitles(showTitles: false),
                                ),
                                rightTitles: const AxisTitles(
                                  sideTitles: SideTitles(showTitles: false),
                                ),
                                leftTitles: AxisTitles(
                                  sideTitles: SideTitles(
                                    showTitles: true,
                                    reservedSize: 34,
                                    interval: 25,
                                    getTitlesWidget: (v, _) => Text(
                                      '${v.toInt()}%',
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: theme.colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                ),
                                bottomTitles: AxisTitles(
                                  sideTitles: SideTitles(
                                    showTitles: true,
                                    reservedSize: 22,
                                    interval: _range == _RangePreset.days90
                                        ? 15
                                        : _range == _RangePreset.days30
                                            ? 6
                                            : 2,
                                    getTitlesWidget: (v, _) {
                                      final i = v.toInt();
                                      if (i < 0 || i >= dailyPoints.length) {
                                        return const SizedBox.shrink();
                                      }
                                      return Text(
                                        dailyPoints[i].label,
                                        style: TextStyle(
                                          fontSize: 10,
                                          color: theme.colorScheme.onSurfaceVariant,
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ),
                              lineBarsData: [
                                LineChartBarData(
                                  spots: [
                                    for (var i = 0; i < dailyPoints.length; i++)
                                      if (dailyPoints[i].rate != null)
                                        FlSpot(
                                          i.toDouble(),
                                          dailyPoints[i].rate! * 100,
                                        ),
                                  ],
                                  isCurved: false,
                                  color: AppTokens.chartBlue,
                                  barWidth: 2,
                                  dotData: FlDotData(
                                    show: dailyPoints.length <= 31,
                                    getDotPainter: (_, _, _, _) =>
                                        FlDotCirclePainter(
                                      radius: 2.8,
                                      color: isDark
                                          ? AppTokens.darkSurface
                                          : Colors.white,
                                      strokeColor: AppTokens.chartBlue,
                                      strokeWidth: 1.5,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Day-of-week bar chart
                  BeaverCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Day-of-Week Breakdown',
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          height: 170,
                          child: BarChart(
                            BarChartData(
                              maxY: 100,
                              gridData: FlGridData(
                                show: true,
                                drawVerticalLine: false,
                                horizontalInterval: 25,
                                getDrawingHorizontalLine: (_) => FlLine(
                                  color: theme.dividerColor,
                                  strokeWidth: 1,
                                ),
                              ),
                              borderData: FlBorderData(show: false),
                              titlesData: FlTitlesData(
                                topTitles: const AxisTitles(
                                  sideTitles: SideTitles(showTitles: false),
                                ),
                                rightTitles: const AxisTitles(
                                  sideTitles: SideTitles(showTitles: false),
                                ),
                                leftTitles: AxisTitles(
                                  sideTitles: SideTitles(
                                    showTitles: true,
                                    reservedSize: 34,
                                    interval: 25,
                                    getTitlesWidget: (v, _) => Text(
                                      '${v.toInt()}%',
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: theme.colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                ),
                                bottomTitles: AxisTitles(
                                  sideTitles: SideTitles(
                                    showTitles: true,
                                    getTitlesWidget: (v, _) {
                                      final i = v.toInt();
                                      if (i < 0 || i >= weekdayPoints.length) {
                                        return const SizedBox.shrink();
                                      }
                                      return Padding(
                                        padding: const EdgeInsets.only(top: 6),
                                        child: Text(
                                          weekdayPoints[i].label,
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: theme.colorScheme.onSurfaceVariant,
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ),
                              barGroups: [
                                for (var i = 0; i < weekdayPoints.length; i++)
                                  BarChartGroupData(
                                    x: i,
                                    barRods: [
                                      BarChartRodData(
                                        toY: (weekdayPoints[i].rate ?? 0) * 100,
                                        color: AppTokens.chartBlue,
                                        width: 18,
                                        borderRadius: const BorderRadius.vertical(
                                          top: Radius.circular(3),
                                        ),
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
                  const SizedBox(height: 12),

                  // Excel-style sortable summary table
                  BeaverCard(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('Habit Summary', style: theme.textTheme.titleMedium),
                        const SizedBox(height: 8),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: DataTable(
                            sortColumnIndex: _sortColumnIndex,
                            sortAscending: _sortAscending,
                            headingRowHeight: 38,
                            dataRowMinHeight: 38,
                            dataRowMaxHeight: 42,
                            columnSpacing: 20,
                            columns: [
                              _col('Habit', 0),
                              _col('Due', 1, numeric: true),
                              _col('Done', 2, numeric: true),
                              _col('Skip', 3, numeric: true),
                              _col('Missed', 4, numeric: true),
                              _col('Rate %', 5, numeric: true),
                              _col('Streak', 6, numeric: true),
                              _col('Best', 7, numeric: true),
                            ],
                            rows: [
                              for (final s in statsList)
                                DataRow(
                                  cells: [
                                    DataCell(
                                      InkWell(
                                        onTap: () => context.go('/habit/${s.habitId}'),
                                        child: Text(
                                          s.habitName,
                                          style: TextStyle(
                                            color: theme.colorScheme.primary,
                                          ),
                                        ),
                                      ),
                                    ),
                                    DataCell(Text('${s.dueDays}')),
                                    DataCell(Text('${s.doneCount}')),
                                    DataCell(Text('${s.skippedCount}')),
                                    DataCell(Text('${s.missedCount}')),
                                    DataCell(
                                      Text(
                                        s.completionRate == null
                                            ? '—'
                                            : '${(s.completionRate! * 100).toStringAsFixed(1)}%',
                                      ),
                                    ),
                                    DataCell(Text('${s.activeStreak}')),
                                    DataCell(Text('${s.longestStreak}')),
                                  ],
                                ),
                            ],
                          ),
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

  DataColumn _col(String label, int index, {bool numeric = false}) {
    return DataColumn(
      label: Text(label),
      numeric: numeric,
      onSort: (colIdx, asc) => setState(() {
        _sortColumnIndex = colIdx;
        _sortAscending = asc;
      }),
    );
  }

  Widget _kpiCard(ThemeData theme, double width, String label, String value) {
    return SizedBox(
      width: width,
      child: BeaverCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: theme.textTheme.bodySmall),
            const SizedBox(height: 4),
            Text(
              value,
              style: theme.textTheme.headlineSmall?.copyWith(fontSize: 22),
            ),
          ],
        ),
      ),
    );
  }
}
