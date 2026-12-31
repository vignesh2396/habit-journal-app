import 'dart:convert';
import 'dart:typed_data';

import 'package:csv/csv.dart';
import 'package:excel/excel.dart';

import 'dates.dart';
import 'models/domain_models.dart';
import 'streak_engine.dart';

/// Pure Dart exporter for multi-sheet `.xlsx`, tidy `.csv`, and lossless `.json`.
class ExcelExporter {
  ExcelExporter._();

  /// Generates a multi-sheet `.xlsx` workbook:
  /// - One tab per year containing the Habit × Day matrix (rows = habits, cols = dates)
  /// - `Summary` tab (due days, done, skipped, missed, completion %, streaks)
  /// - `Journal` tab (Date, Template, Prompts, Markdown body, Tags)
  static Uint8List exportXlsx({
    required List<Habit> habits,
    required List<HabitLog> logs,
    required List<PromptTemplate> templates,
    required List<JournalEntry> journalEntries,
    DateTime? today,
  }) {
    final refToday = LocalDate.dateOnly(today ?? LocalDate.today());
    final activeHabits = habits.where((h) => !h.isDeleted).toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    final activeLogs = logs.where((l) => !l.isDeleted).toList();
    final activeJournals = journalEntries.where((j) => !j.isDeleted).toList()
      ..sort((a, b) => a.entryDate.compareTo(b.entryDate));
    final templateMap = {
      for (final t in templates) t.id: t.title,
    };

    final excel = Excel.createExcel();
    final defaultSheet = excel.getDefaultSheet();

    // Determine years present in logs or current year.
    final years = <int>{refToday.year};
    for (final l in activeLogs) {
      final d = LocalDate.tryParse(l.logDate);
      if (d != null) years.add(d.year);
    }
    final sortedYears = years.toList()..sort();

    final logsByHabitDate = <String, Map<String, HabitLog>>{};
    for (final l in activeLogs) {
      logsByHabitDate.putIfAbsent(l.habitId, () => {})[l.logDate] = l;
    }

    for (final year in sortedYears) {
      final sheetName = 'Matrix $year';
      final sheet = excel[sheetName];
      final start = DateTime(year, 1, 1);
      final end = year == refToday.year ? refToday : DateTime(year, 12, 31);
      final dates = LocalDate.range(start, end);

      sheet.appendRow([
        TextCellValue('Habit'),
        for (final d in dates) TextCellValue(LocalDate.format(d)),
      ]);

      for (final h in activeHabits) {
        final byDate = logsByHabitDate[h.id] ?? const {};
        sheet.appendRow([
          TextCellValue(h.name),
          for (final d in dates)
            TextCellValue(_encodeMatrixCell(byDate[LocalDate.format(d)])),
        ]);
      }
    }

    // Summary tab
    final summary = excel['Summary'];
    summary.appendRow([
      TextCellValue('Habit'),
      TextCellValue('Schedule'),
      TextCellValue('Due Days'),
      TextCellValue('Done'),
      TextCellValue('Skipped'),
      TextCellValue('Missed'),
      TextCellValue('Completion %'),
      TextCellValue('Active Streak'),
      TextCellValue('Longest Streak'),
    ]);
    for (final h in activeHabits) {
      final st = StreakEngine.computeStats(h, activeLogs, today: refToday);
      summary.appendRow([
        TextCellValue(h.name),
        TextCellValue(h.scheduleType.label),
        IntCellValue(st.dueDays),
        IntCellValue(st.doneCount),
        IntCellValue(st.skippedCount),
        IntCellValue(st.missedCount),
        TextCellValue(
          st.completionRate == null
              ? '—'
              : '${(st.completionRate! * 100).toStringAsFixed(1)}%',
        ),
        IntCellValue(st.activeStreak),
        IntCellValue(st.longestStreak),
      ]);
    }

    // Journal tab
    final journalSheet = excel['Journal'];
    journalSheet.appendRow([
      TextCellValue('Date'),
      TextCellValue('Template'),
      TextCellValue('Prompts'),
      TextCellValue('Body (Markdown)'),
      TextCellValue('Tags'),
    ]);
    for (final j in activeJournals) {
      final promptsText = j.promptAnswers.values
          .where((p) => p.answer.trim().isNotEmpty)
          .map((p) => '${p.label}: ${p.answer}')
          .join('\n');
      journalSheet.appendRow([
        TextCellValue(j.entryDate),
        TextCellValue(templateMap[j.templateId] ?? ''),
        TextCellValue(promptsText),
        TextCellValue(j.bodyMarkdown),
        TextCellValue(j.tags.join(', ')),
      ]);
    }

    if (defaultSheet != null &&
        defaultSheet != 'Summary' &&
        defaultSheet != 'Journal' &&
        !sortedYears.any((y) => defaultSheet == 'Matrix $y')) {
      excel.delete(defaultSheet);
    }

    final encoded = excel.encode();
    return Uint8List.fromList(encoded ?? const []);
  }

  /// Generates tidy long-format `habit_logs.csv` (`date,habit,status,note`).
  static String exportHabitLogsCsv({
    required List<Habit> habits,
    required List<HabitLog> logs,
  }) {
    final habitNames = {for (final h in habits) h.id: h.name};
    final activeLogs = logs.where((l) => !l.isDeleted).toList()
      ..sort((a, b) {
        final cmp = a.logDate.compareTo(b.logDate);
        if (cmp != 0) return cmp;
        return (habitNames[a.habitId] ?? '').compareTo(habitNames[b.habitId] ?? '');
      });

    final rows = <List<dynamic>>[
      ['date', 'habit', 'status', 'note'],
      for (final l in activeLogs)
        [
          l.logDate,
          habitNames[l.habitId] ?? l.habitId,
          l.status.toDbValue(),
          l.note,
        ],
    ];
    return csv.encode(rows);
  }

  /// Generates tidy `journal_entries.csv`.
  static String exportJournalCsv({
    required List<PromptTemplate> templates,
    required List<JournalEntry> journalEntries,
  }) {
    final templateMap = {for (final t in templates) t.id: t.title};
    final active = journalEntries.where((j) => !j.isDeleted).toList()
      ..sort((a, b) => a.entryDate.compareTo(b.entryDate));
    final rows = <List<dynamic>>[
      ['date', 'template', 'prompts_json', 'body_markdown', 'tags'],
      for (final j in active)
        [
          j.entryDate,
          templateMap[j.templateId] ?? '',
          jsonEncode(j.promptAnswers.map((k, v) => MapEntry(k, v.toJson()))),
          j.bodyMarkdown,
          j.tags.join(';'),
        ],
    ];
    return csv.encode(rows);
  }

  /// Generates a full lossless JSON backup snapshot.
  static String exportJsonSnapshot({
    required List<Habit> habits,
    required List<HabitLog> logs,
    required List<PromptTemplate> templates,
    required List<JournalEntry> journalEntries,
  }) {
    final snapshot = AppSnapshot(
      habits: habits.where((h) => !h.isDeleted).toList(),
      habitLogs: logs.where((l) => !l.isDeleted).toList(),
      promptTemplates: templates.where((t) => !t.isDeleted).toList(),
      journalEntries: journalEntries.where((j) => !j.isDeleted).toList(),
      exportedAt: LocalDate.nowUtcIso(),
    );
    return const JsonEncoder.withIndent('  ').convert(snapshot.toJson());
  }

  static AppSnapshot parseJsonSnapshot(String jsonText) {
    final decoded = jsonDecode(jsonText) as Map<String, dynamic>;
    return AppSnapshot.fromJson(decoded);
  }

  static String _encodeMatrixCell(HabitLog? log) {
    if (log == null) return '';
    if (log.note.trim().isNotEmpty) {
      if (log.status == LogStatus.skip) return 'skip: ${log.note}';
      if (log.status == LogStatus.missed) return 'missed: ${log.note}';
      return log.note;
    }
    switch (log.status) {
      case LogStatus.done:
        return '1';
      case LogStatus.missed:
        return '0';
      case LogStatus.skip:
        return 's';
    }
  }
}
