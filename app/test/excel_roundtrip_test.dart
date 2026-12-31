import 'package:habit_journal_app/domain/excel_exporter.dart';
import 'package:habit_journal_app/domain/excel_importer.dart';
import 'package:habit_journal_app/domain/models/domain_models.dart';
import 'package:test/test.dart';

void main() {
  test('xlsx export -> import roundtrip preserves notes and is idempotent on re-import', () {
    final habits = [
      const Habit(
        id: 'hab000000000001',
        owner: 'local',
        name: 'Table Tennis',
        startDate: '2026-12-20',
        clientUpdatedAt: '2026-12-27T00:00:00Z',
      ),
      const Habit(
        id: 'hab000000000002',
        owner: 'local',
        name: 'Running',
        startDate: '2026-12-20',
        clientUpdatedAt: '2026-12-27T00:00:00Z',
      ),
    ];
    final logs = [
      const HabitLog(
        id: 'log000000000001',
        owner: 'local',
        habitId: 'hab000000000001',
        logDate: '2026-12-24',
        status: LogStatus.done,
        note: 'Won 3-1',
        clientUpdatedAt: '2026-12-27T00:00:00Z',
      ),
      const HabitLog(
        id: 'log000000000002',
        owner: 'local',
        habitId: 'hab000000000002',
        logDate: '2026-12-25',
        status: LogStatus.skip,
        clientUpdatedAt: '2026-12-27T00:00:00Z',
      ),
    ];

    final bytes = ExcelExporter.exportXlsx(
      habits: habits,
      logs: logs,
      templates: const [],
      journalEntries: const [],
      today: DateTime(2026, 12, 27),
    );
    expect(bytes, isNotEmpty);

    final sheets = ExcelImporter.inspectWorkbook(bytes);
    expect(sheets.any((s) => s.name == 'Matrix 2026'), isTrue);

    final matrixCfg = sheets.firstWhere((s) => s.name == 'Matrix 2026');
    final configs = [
      SheetImportConfig(
        sheetName: matrixCfg.name,
        role: ImportSheetRole.habitMatrix,
        dateHeaderRow: matrixCfg.suggestedDateHeaderRow,
        habitNameCol: 0,
        firstDataRow: matrixCfg.suggestedFirstDataRow,
      ),
    ];

    final plan1 = ExcelImporter.buildImportPlan(
      bytes: bytes,
      configs: configs,
      tokenMap: const ImportTokenMap(),
      existingHabits: habits,
      existingLogs: logs,
      existingJournalEntries: const [],
    );

    expect(plan1.newHabits, isEmpty);
    expect(plan1.doneCount, 1);
    expect(plan1.skipCount, 1);
    expect(plan1.noteCount, 1);
    expect(plan1.logs.firstWhere((l) => l.logDate == '2026-12-24').note, 'Won 3-1');
    // Idempotent ID reuse on existing logs
    expect(plan1.logs.firstWhere((l) => l.logDate == '2026-12-24').id, 'log000000000001');
  });

  test('json snapshot roundtrip is lossless', () {
    final json = ExcelExporter.exportJsonSnapshot(
      habits: const [
        Habit(
          id: 'hab000000000001',
          owner: 'local',
          name: 'Reading',
          startDate: '2026-12-01',
          clientUpdatedAt: '2026-12-27T00:00:00Z',
        ),
      ],
      logs: const [
        HabitLog(
          id: 'log000000000001',
          owner: 'local',
          habitId: 'hab000000000001',
          logDate: '2026-12-26',
          status: LogStatus.done,
          note: '20 pages',
          clientUpdatedAt: '2026-12-27T00:00:00Z',
        ),
      ],
      templates: const [],
      journalEntries: const [
        JournalEntry(
          id: 'jrn000000000001',
          owner: 'local',
          entryDate: '2026-12-26',
          promptAnswers: {
            'p1': PromptAnswer(label: '3 Wins', answer: 'Shipped core'),
          },
          bodyMarkdown: '# Day note\nFelt focused.',
          tags: ['focus'],
          clientUpdatedAt: '2026-12-27T00:00:00Z',
        ),
      ],
    );

    final snap = ExcelExporter.parseJsonSnapshot(json);
    expect(snap.habits.single.name, 'Reading');
    expect(snap.habitLogs.single.note, '20 pages');
    expect(snap.journalEntries.single.promptAnswers['p1']!.label, '3 Wins');
    expect(snap.journalEntries.single.tags, ['focus']);
  });
}
