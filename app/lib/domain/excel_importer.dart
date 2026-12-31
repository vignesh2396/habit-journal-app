import 'dart:typed_data';

import 'package:excel/excel.dart';

import 'dates.dart';
import 'ids.dart';
import 'models/domain_models.dart';

enum ImportSheetRole { habitMatrix, journal, skip }

enum UnparseableBehavior { doneWithNote, skipWithNote, ignore }

class ImportTokenMap {
  const ImportTokenMap({
    this.doneTokens = const [
      '1', 'y', 'yes', 'x', '✓', '✔', 'true', 'done', 'd',
    ],
    this.missedTokens = const [
      '0', 'n', 'no', '✗', '✘', 'false', 'm',
    ],
    this.skipTokens = const [
      's', 'skip', 'rest', 'r', '-', 'na', 'n/a',
    ],
    this.unparseableBehavior = UnparseableBehavior.doneWithNote,
  });

  final List<String> doneTokens;
  final List<String> missedTokens;
  final List<String> skipTokens;
  final UnparseableBehavior unparseableBehavior;

  ImportTokenMap copyWith({
    List<String>? doneTokens,
    List<String>? missedTokens,
    List<String>? skipTokens,
    UnparseableBehavior? unparseableBehavior,
  }) {
    return ImportTokenMap(
      doneTokens: doneTokens ?? this.doneTokens,
      missedTokens: missedTokens ?? this.missedTokens,
      skipTokens: skipTokens ?? this.skipTokens,
      unparseableBehavior: unparseableBehavior ?? this.unparseableBehavior,
    );
  }

  /// Parses a trimmed, case-insensitive cell string into `(status, note)`.
  /// Returns `null` when the cell is empty or explicitly ignored.
  ({LogStatus status, String note, bool wasUnparseable})? parseCell(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final lower = trimmed.toLowerCase();

    if (doneTokens.any((t) => t.trim().toLowerCase() == lower)) {
      return (status: LogStatus.done, note: '', wasUnparseable: false);
    }
    if (missedTokens.any((t) => t.trim().toLowerCase() == lower)) {
      return (status: LogStatus.missed, note: '', wasUnparseable: false);
    }
    if (skipTokens.any((t) => t.trim().toLowerCase() == lower)) {
      return (status: LogStatus.skip, note: '', wasUnparseable: false);
    }

    switch (unparseableBehavior) {
      case UnparseableBehavior.doneWithNote:
        return (status: LogStatus.done, note: trimmed, wasUnparseable: true);
      case UnparseableBehavior.skipWithNote:
        return (status: LogStatus.skip, note: trimmed, wasUnparseable: true);
      case UnparseableBehavior.ignore:
        return null;
    }
  }
}

class SheetInspection {
  const SheetInspection({
    required this.name,
    required this.rowCount,
    required this.colCount,
    required this.sampleRows,
    required this.suggestedRole,
    required this.suggestedDateHeaderRow,
    required this.suggestedHabitNameCol,
    required this.suggestedFirstDataRow,
  });

  final String name;
  final int rowCount;
  final int colCount;
  final List<List<String>> sampleRows;
  final ImportSheetRole suggestedRole;
  final int suggestedDateHeaderRow; // 0-indexed
  final int suggestedHabitNameCol; // 0-indexed
  final int suggestedFirstDataRow; // 0-indexed
}

class SheetImportConfig {
  const SheetImportConfig({
    required this.sheetName,
    required this.role,
    this.dateHeaderRow = 0,
    this.habitNameCol = 0,
    this.firstDataRow = 1,
    this.journalDateCol = 0,
    this.journalBodyCol = 1,
    this.journalPromptCols = const [],
  });

  final String sheetName;
  final ImportSheetRole role;
  final int dateHeaderRow;
  final int habitNameCol;
  final int firstDataRow;
  final int journalDateCol;
  final int journalBodyCol;
  final List<int> journalPromptCols;

  SheetImportConfig copyWith({
    ImportSheetRole? role,
    int? dateHeaderRow,
    int? habitNameCol,
    int? firstDataRow,
    int? journalDateCol,
    int? journalBodyCol,
    List<int>? journalPromptCols,
  }) {
    return SheetImportConfig(
      sheetName: sheetName,
      role: role ?? this.role,
      dateHeaderRow: dateHeaderRow ?? this.dateHeaderRow,
      habitNameCol: habitNameCol ?? this.habitNameCol,
      firstDataRow: firstDataRow ?? this.firstDataRow,
      journalDateCol: journalDateCol ?? this.journalDateCol,
      journalBodyCol: journalBodyCol ?? this.journalBodyCol,
      journalPromptCols: journalPromptCols ?? this.journalPromptCols,
    );
  }
}

class ParsedUnparseableCell {
  const ParsedUnparseableCell({
    required this.sheetName,
    required this.habitName,
    required this.dateKey,
    required this.rawValue,
  });

  final String sheetName;
  final String habitName;
  final String dateKey;
  final String rawValue;
}

class ImportPlan {
  const ImportPlan({
    required this.includedTabs,
    required this.newHabits,
    required this.matchedHabitNames,
    required this.logs,
    required this.journalEntries,
    required this.doneCount,
    required this.missedCount,
    required this.skipCount,
    required this.noteCount,
    required this.minDateKey,
    required this.maxDateKey,
    required this.unparseableCells,
  });

  final int includedTabs;
  final List<Habit> newHabits;
  final List<String> matchedHabitNames;
  final List<HabitLog> logs;
  final List<JournalEntry> journalEntries;
  final int doneCount;
  final int missedCount;
  final int skipCount;
  final int noteCount;
  final String? minDateKey;
  final String? maxDateKey;
  final List<ParsedUnparseableCell> unparseableCells;
}

/// Pure Dart multi-tab `.xlsx` importer with dry-run preview and idempotent IDs.
class ExcelImporter {
  ExcelImporter._();

  static List<SheetInspection> inspectWorkbook(Uint8List bytes) {
    final excel = Excel.decodeBytes(bytes);
    final results = <SheetInspection>[];

    for (final entry in excel.tables.entries) {
      final name = entry.key;
      final sheet = entry.value;
      final rows = sheet.rows
          .map((row) => row.map(_cellToString).toList())
          .toList();
      final rowCount = rows.length;
      final colCount = rows.fold<int>(0, (m, r) => r.length > m ? r.length : m);
      final lowerName = name.toLowerCase();

      ImportSheetRole role;
      if (lowerName.contains('summary') || lowerName.contains('readme')) {
        role = ImportSheetRole.skip;
      } else if (lowerName.contains('journal') ||
          lowerName.contains('diary') ||
          lowerName.contains('notes')) {
        role = ImportSheetRole.journal;
      } else {
        role = ImportSheetRole.habitMatrix;
      }

      // Auto-detect date header row within first 6 rows.
      var bestRow = 0;
      var bestScore = -1;
      final hint = LocalDate.inferYearMonthFromTab(
        name,
        fallbackYear: LocalDate.today().year,
      );
      for (var r = 0; r < rows.length && r < 6; r++) {
        var score = 0;
        for (var c = 1; c < rows[r].length; c++) {
          if (LocalDate.tryParseFlexible(
                rows[r][c],
                hintYear: hint.year,
                hintMonth: hint.month,
              ) !=
              null) {
            score++;
          }
        }
        if (score > bestScore) {
          bestScore = score;
          bestRow = r;
        }
      }

      results.add(SheetInspection(
        name: name,
        rowCount: rowCount,
        colCount: colCount,
        sampleRows: rows.take(6).toList(),
        suggestedRole: role,
        suggestedDateHeaderRow: bestRow,
        suggestedHabitNameCol: 0,
        suggestedFirstDataRow: (bestRow + 1).clamp(0, rowCount),
      ));
    }

    return results;
  }

  /// Parses the workbook using [configs] and [tokenMap] into a dry-run [ImportPlan].
  static ImportPlan buildImportPlan({
    required Uint8List bytes,
    required List<SheetImportConfig> configs,
    required ImportTokenMap tokenMap,
    required List<Habit> existingHabits,
    required List<HabitLog> existingLogs,
    required List<JournalEntry> existingJournalEntries,
    String owner = 'local',
  }) {
    final excel = Excel.decodeBytes(bytes);
    final nowIso = LocalDate.nowUtcIso();

    final habitByLowerName = <String, Habit>{
      for (final h in existingHabits)
        if (!h.isDeleted) h.name.trim().toLowerCase(): h,
    };
    final logIdByKey = <String, String>{
      for (final l in existingLogs) '${l.habitId}::${l.logDate}': l.id,
    };
    final journalIdByDate = <String, String>{
      for (final j in existingJournalEntries) j.entryDate: j.id,
    };

    final newHabits = <Habit>[];
    final matchedNames = <String>{};
    final logsByKey = <String, HabitLog>{};
    final journalsByDate = <String, JournalEntry>{};
    final unparseable = <ParsedUnparseableCell>[];

    var includedTabs = 0;
    var doneCount = 0;
    var missedCount = 0;
    var skipCount = 0;
    var noteCount = 0;
    String? minDateKey;
    String? maxDateKey;

    void trackDate(String key) {
      if (minDateKey == null || key.compareTo(minDateKey!) < 0) minDateKey = key;
      if (maxDateKey == null || key.compareTo(maxDateKey!) > 0) maxDateKey = key;
    }

    for (final cfg in configs) {
      if (cfg.role == ImportSheetRole.skip) continue;
      final sheet = excel.tables[cfg.sheetName];
      if (sheet == null) continue;
      includedTabs++;

      final rows = sheet.rows
          .map((row) => row.map(_cellToString).toList())
          .toList();
      if (rows.isEmpty) continue;

      final hint = LocalDate.inferYearMonthFromTab(
        cfg.sheetName,
        fallbackYear: LocalDate.today().year,
      );

      if (cfg.role == ImportSheetRole.habitMatrix) {
        if (cfg.dateHeaderRow >= rows.length) continue;
        final headerRow = rows[cfg.dateHeaderRow];
        final dateByCol = <int, String>{};
        for (var c = 0; c < headerRow.length; c++) {
          if (c == cfg.habitNameCol) continue;
          final parsed = LocalDate.tryParseFlexible(
            headerRow[c],
            hintYear: hint.year,
            hintMonth: hint.month,
          );
          if (parsed != null) {
            dateByCol[c] = LocalDate.format(parsed);
          }
        }
        if (dateByCol.isEmpty) continue;

        for (var r = cfg.firstDataRow; r < rows.length; r++) {
          final row = rows[r];
          if (cfg.habitNameCol >= row.length) continue;
          final habitName = row[cfg.habitNameCol].trim();
          if (habitName.isEmpty) continue;

          final lower = habitName.toLowerCase();
          var habit = habitByLowerName[lower];
          if (habit == null) {
            habit = Habit(
              id: IdGenerator.newId(),
              owner: owner,
              name: habitName,
              colorHex: _paletteColor(habitByLowerName.length),
              scheduleType: ScheduleType.daily,
              startDate: LocalDate.todayKey(),
              sortOrder: habitByLowerName.length,
              clientUpdatedAt: nowIso,
              isDirty: true,
            );
            habitByLowerName[lower] = habit;
            newHabits.add(habit);
          } else {
            matchedNames.add(habit.name);
          }

          for (final colEntry in dateByCol.entries) {
            final col = colEntry.key;
            final dateKey = colEntry.value;
            if (col >= row.length) continue;
            final raw = row[col];
            final parsed = tokenMap.parseCell(raw);
            if (parsed == null) continue;

            trackDate(dateKey);
            final dedupeKey = '${habit.id}::$dateKey';
            final id = logIdByKey[dedupeKey] ?? IdGenerator.newId();
            logIdByKey[dedupeKey] = id;

            logsByKey[dedupeKey] = HabitLog(
              id: id,
              owner: owner,
              habitId: habit.id,
              logDate: dateKey,
              status: parsed.status,
              note: parsed.note,
              clientUpdatedAt: nowIso,
              isDirty: true,
            );

            if (parsed.status == LogStatus.done) doneCount++;
            if (parsed.status == LogStatus.missed) missedCount++;
            if (parsed.status == LogStatus.skip) skipCount++;
            if (parsed.note.isNotEmpty) noteCount++;
            if (parsed.wasUnparseable) {
              unparseable.add(ParsedUnparseableCell(
                sheetName: cfg.sheetName,
                habitName: habitName,
                dateKey: dateKey,
                rawValue: raw.trim(),
              ));
            }
          }
        }
      } else if (cfg.role == ImportSheetRole.journal) {
        final headerRow =
            cfg.dateHeaderRow < rows.length ? rows[cfg.dateHeaderRow] : const <String>[];
        for (var r = cfg.firstDataRow; r < rows.length; r++) {
          final row = rows[r];
          if (cfg.journalDateCol >= row.length) continue;
          final parsedDate = LocalDate.tryParseFlexible(
            row[cfg.journalDateCol],
            hintYear: hint.year,
            hintMonth: hint.month,
          );
          if (parsedDate == null) continue;
          final dateKey = LocalDate.format(parsedDate);
          trackDate(dateKey);

          final body = cfg.journalBodyCol < row.length
              ? row[cfg.journalBodyCol].trim()
              : '';
          final answers = <String, PromptAnswer>{};
          for (final pCol in cfg.journalPromptCols) {
            if (pCol >= row.length) continue;
            final val = row[pCol].trim();
            if (val.isEmpty) continue;
            final label = pCol < headerRow.length && headerRow[pCol].trim().isNotEmpty
                ? headerRow[pCol].trim()
                : 'Prompt ${pCol + 1}';
            answers['import_$pCol'] = PromptAnswer(label: label, answer: val);
          }

          if (body.isEmpty && answers.isEmpty) continue;

          final id = journalIdByDate[dateKey] ?? IdGenerator.newId();
          journalIdByDate[dateKey] = id;
          journalsByDate[dateKey] = JournalEntry(
            id: id,
            owner: owner,
            entryDate: dateKey,
            promptAnswers: answers,
            bodyMarkdown: body,
            clientUpdatedAt: nowIso,
            isDirty: true,
          );
        }
      }
    }

    // Align new habit start dates to earliest imported log date for that habit.
    final adjustedNewHabits = newHabits.map((h) {
      String earliest = h.startDate;
      for (final log in logsByKey.values) {
        if (log.habitId == h.id && log.logDate.compareTo(earliest) < 0) {
          earliest = log.logDate;
        }
      }
      return h.copyWith(startDate: earliest);
    }).toList();

    return ImportPlan(
      includedTabs: includedTabs,
      newHabits: adjustedNewHabits,
      matchedHabitNames: matchedNames.toList()..sort(),
      logs: logsByKey.values.toList(),
      journalEntries: journalsByDate.values.toList(),
      doneCount: doneCount,
      missedCount: missedCount,
      skipCount: skipCount,
      noteCount: noteCount,
      minDateKey: minDateKey,
      maxDateKey: maxDateKey,
      unparseableCells: unparseable,
    );
  }

  static String _cellToString(Data? cell) {
    final value = cell?.value;
    if (value == null) return '';
    if (value is TextCellValue) return value.value.toString();
    if (value is IntCellValue) return value.value.toString();
    if (value is DoubleCellValue) {
      final v = value.value;
      if (v == v.roundToDouble()) return v.toInt().toString();
      return v.toString();
    }
    if (value is BoolCellValue) return value.value ? 'true' : 'false';
    if (value is DateCellValue) {
      return LocalDate.format(DateTime(value.year, value.month, value.day));
    }
    if (value is DateTimeCellValue) {
      return LocalDate.format(DateTime(value.year, value.month, value.day));
    }
    return value.toString();
  }

  static String _paletteColor(int index) {
    const palette = [
      '#1976D2',
      '#26A69A',
      '#22C55E',
      '#F59E0B',
      '#6366F1',
      '#EC4899',
      '#0EA5E9',
      '#8B5CF6',
    ];
    return palette[index % palette.length];
  }
}
