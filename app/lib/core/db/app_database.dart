import 'dart:convert';

import 'package:drift/drift.dart';

import '../../domain/dates.dart';
import '../../domain/models/domain_models.dart';
import 'connection/connection.dart';

part 'app_database.g.dart';

@DataClassName('HabitRow')
class HabitsTable extends Table {
  @override
  String get tableName => 'habits';

  TextColumn get id => text()();
  TextColumn get owner => text().withDefault(const Constant('local'))();
  TextColumn get name => text()();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get colorHex => text().withDefault(const Constant('#1976D2'))();
  TextColumn get iconName => text().withDefault(const Constant('check_circle'))();
  TextColumn get scheduleType => text().withDefault(const Constant('daily'))();
  TextColumn get scheduleDaysJson =>
      text().withDefault(const Constant('[1,2,3,4,5,6,7]'))();
  IntColumn get targetPerWeek => integer().withDefault(const Constant(7))();
  TextColumn get startDate => text()();
  TextColumn get archivedAt => text().nullable()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  TextColumn get reminderTime => text().nullable()();
  TextColumn get clientUpdatedAt => text()();
  TextColumn get deletedAt => text().nullable()();
  BoolColumn get isDirty => boolean().withDefault(const Constant(true))();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('HabitLogRow')
class HabitLogsTable extends Table {
  @override
  String get tableName => 'habit_logs';

  TextColumn get id => text()();
  TextColumn get owner => text().withDefault(const Constant('local'))();
  TextColumn get habitId => text()();
  TextColumn get logDate => text()();
  TextColumn get status => text()();
  TextColumn get note => text().withDefault(const Constant(''))();
  TextColumn get clientUpdatedAt => text()();
  TextColumn get deletedAt => text().nullable()();
  BoolColumn get isDirty => boolean().withDefault(const Constant(true))();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
        {owner, habitId, logDate},
      ];
}

@DataClassName('PromptTemplateRow')
class PromptTemplatesTable extends Table {
  @override
  String get tableName => 'prompt_templates';

  TextColumn get id => text()();
  TextColumn get owner => text().withDefault(const Constant('local'))();
  TextColumn get title => text()();
  TextColumn get category => text().withDefault(const Constant('custom'))();
  TextColumn get promptsJson => text().withDefault(const Constant('[]'))();
  BoolColumn get isDefaultDaily =>
      boolean().withDefault(const Constant(false))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  TextColumn get archivedAt => text().nullable()();
  TextColumn get clientUpdatedAt => text()();
  TextColumn get deletedAt => text().nullable()();
  BoolColumn get isDirty => boolean().withDefault(const Constant(true))();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('JournalEntryRow')
class JournalEntriesTable extends Table {
  @override
  String get tableName => 'journal_entries';

  TextColumn get id => text()();
  TextColumn get owner => text().withDefault(const Constant('local'))();
  TextColumn get entryDate => text()();
  TextColumn get templateId => text().nullable()();
  TextColumn get promptAnswersJson => text().withDefault(const Constant('{}'))();
  TextColumn get bodyMarkdown => text().withDefault(const Constant(''))();
  TextColumn get tagsJson => text().withDefault(const Constant('[]'))();
  TextColumn get clientUpdatedAt => text()();
  TextColumn get deletedAt => text().nullable()();
  BoolColumn get isDirty => boolean().withDefault(const Constant(true))();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
        {owner, entryDate},
      ];
}

@DataClassName('SyncMetaRow')
class SyncMetaTable extends Table {
  @override
  String get tableName => 'sync_meta';

  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

@DriftDatabase(tables: [
  HabitsTable,
  HabitLogsTable,
  PromptTemplatesTable,
  JournalEntriesTable,
  SyncMetaTable,
])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
      : super(executor ?? openAppConnection());

  @override
  int get schemaVersion => 1;

  // --- Meta key-value helpers ---
  Future<String?> getMeta(String key) async {
    final row = await (select(syncMetaTable)
          ..where((t) => t.key.equals(key)))
        .getSingleOrNull();
    return row?.value;
  }

  Future<void> setMeta(String key, String value) async {
    await into(syncMetaTable).insertOnConflictUpdate(
      SyncMetaTableCompanion.insert(key: key, value: value),
    );
  }

  // --- Habits ---
  Future<List<Habit>> getAllHabits({bool includeDeleted = false}) async {
    final query = select(habitsTable)
      ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]);
    if (!includeDeleted) {
      query.where((t) => t.deletedAt.isNull());
    }
    final rows = await query.get();
    return rows.map(_habitFromRow).toList();
  }

  Future<List<Habit>> getDirtyHabits() async {
    final rows = await (select(habitsTable)
          ..where((t) => t.isDirty.equals(true)))
        .get();
    return rows.map(_habitFromRow).toList();
  }

  Future<void> upsertHabit(Habit h) async {
    await into(habitsTable).insertOnConflictUpdate(_habitToCompanion(h));
  }

  Future<void> softDeleteHabit(String id) async {
    final now = LocalDate.nowUtcIso();
    await (update(habitsTable)..where((t) => t.id.equals(id))).write(
      HabitsTableCompanion(
        deletedAt: Value(now),
        clientUpdatedAt: Value(now),
        isDirty: const Value(true),
      ),
    );
  }

  // --- Habit Logs ---
  Future<List<HabitLog>> getAllHabitLogs({bool includeDeleted = false}) async {
    final query = select(habitLogsTable);
    if (!includeDeleted) {
      query.where((t) => t.deletedAt.isNull());
    }
    final rows = await query.get();
    return rows.map(_logFromRow).toList();
  }

  Future<List<HabitLog>> getDirtyHabitLogs() async {
    final rows = await (select(habitLogsTable)
          ..where((t) => t.isDirty.equals(true)))
        .get();
    return rows.map(_logFromRow).toList();
  }

  Future<HabitLog?> findLogByUnique(
    String owner,
    String habitId,
    String logDate,
  ) async {
    final row = await (select(habitLogsTable)
          ..where((t) =>
              t.owner.equals(owner) &
              t.habitId.equals(habitId) &
              t.logDate.equals(logDate)))
        .getSingleOrNull();
    return row == null ? null : _logFromRow(row);
  }

  Future<void> upsertHabitLog(HabitLog l) async {
    await into(habitLogsTable).insertOnConflictUpdate(_logToCompanion(l));
  }

  /// Replaces a local habit log row with a new ID atomically (used when a
  /// unique-key collision merges against a remote record ID).
  Future<void> replaceHabitLog(String oldId, HabitLog replacement) async {
    await transaction(() async {
      await (delete(habitLogsTable)..where((t) => t.id.equals(oldId))).go();
      await into(habitLogsTable)
          .insertOnConflictUpdate(_logToCompanion(replacement));
    });
  }

  Future<void> softDeleteHabitLog(String id) async {
    final now = LocalDate.nowUtcIso();
    await (update(habitLogsTable)..where((t) => t.id.equals(id))).write(
      HabitLogsTableCompanion(
        deletedAt: Value(now),
        clientUpdatedAt: Value(now),
        isDirty: const Value(true),
      ),
    );
  }

  // --- Prompt Templates ---
  Future<List<PromptTemplate>> getAllTemplates({
    bool includeDeleted = false,
  }) async {
    final query = select(promptTemplatesTable)
      ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]);
    if (!includeDeleted) {
      query.where((t) => t.deletedAt.isNull());
    }
    final rows = await query.get();
    return rows.map(_templateFromRow).toList();
  }

  Future<List<PromptTemplate>> getDirtyTemplates() async {
    final rows = await (select(promptTemplatesTable)
          ..where((t) => t.isDirty.equals(true)))
        .get();
    return rows.map(_templateFromRow).toList();
  }

  Future<void> upsertTemplate(PromptTemplate tpl) async {
    await into(promptTemplatesTable)
        .insertOnConflictUpdate(_templateToCompanion(tpl));
  }

  Future<void> softDeleteTemplate(String id) async {
    final now = LocalDate.nowUtcIso();
    await (update(promptTemplatesTable)..where((t) => t.id.equals(id))).write(
      PromptTemplatesTableCompanion(
        deletedAt: Value(now),
        clientUpdatedAt: Value(now),
        isDirty: const Value(true),
      ),
    );
  }

  // --- Journal Entries ---
  Future<List<JournalEntry>> getAllJournalEntries({
    bool includeDeleted = false,
  }) async {
    final query = select(journalEntriesTable)
      ..orderBy([(t) => OrderingTerm.desc(t.entryDate)]);
    if (!includeDeleted) {
      query.where((t) => t.deletedAt.isNull());
    }
    final rows = await query.get();
    return rows.map(_journalFromRow).toList();
  }

  Future<List<JournalEntry>> getDirtyJournalEntries() async {
    final rows = await (select(journalEntriesTable)
          ..where((t) => t.isDirty.equals(true)))
        .get();
    return rows.map(_journalFromRow).toList();
  }

  Future<JournalEntry?> findJournalByDate(String owner, String entryDate) async {
    final row = await (select(journalEntriesTable)
          ..where((t) => t.owner.equals(owner) & t.entryDate.equals(entryDate)))
        .getSingleOrNull();
    return row == null ? null : _journalFromRow(row);
  }

  Future<void> upsertJournalEntry(JournalEntry entry) async {
    await into(journalEntriesTable)
        .insertOnConflictUpdate(_journalToCompanion(entry));
  }

  /// Replaces a local journal entry row with a new ID atomically (used when a
  /// unique-key collision merges against a remote record ID).
  Future<void> replaceJournalEntry(
    String oldId,
    JournalEntry replacement,
  ) async {
    await transaction(() async {
      await (delete(journalEntriesTable)..where((t) => t.id.equals(oldId)))
          .go();
      await into(journalEntriesTable)
          .insertOnConflictUpdate(_journalToCompanion(replacement));
    });
  }

  // --- Atomic batch commit (Excel import / JSON restore) ---
  Future<void> commitImportTransaction({
    required List<Habit> newHabits,
    required List<HabitLog> logs,
    required List<JournalEntry> journals,
    List<PromptTemplate> templates = const [],
  }) async {
    await transaction(() async {
      for (final h in newHabits) {
        await into(habitsTable).insertOnConflictUpdate(_habitToCompanion(h));
      }
      for (final tpl in templates) {
        await into(promptTemplatesTable)
            .insertOnConflictUpdate(_templateToCompanion(tpl));
      }
      for (final l in logs) {
        final existing = await findLogByUnique(l.owner, l.habitId, l.logDate);
        if (existing != null && existing.id != l.id) {
          await (update(habitLogsTable)
                ..where((t) => t.id.equals(existing.id)))
              .write(HabitLogsTableCompanion(
            status: Value(l.status.toDbValue()),
            note: Value(l.note),
            clientUpdatedAt: Value(l.clientUpdatedAt),
            deletedAt: const Value(null),
            isDirty: const Value(true),
          ));
        } else {
          await into(habitLogsTable).insertOnConflictUpdate(_logToCompanion(l));
        }
      }
      for (final j in journals) {
        final existing = await findJournalByDate(j.owner, j.entryDate);
        if (existing != null && existing.id != j.id) {
          await (update(journalEntriesTable)
                ..where((t) => t.id.equals(existing.id)))
              .write(JournalEntriesTableCompanion(
            templateId: Value(j.templateId),
            promptAnswersJson: Value(
              jsonEncode(j.promptAnswers.map((k, v) => MapEntry(k, v.toJson()))),
            ),
            bodyMarkdown: Value(j.bodyMarkdown),
            tagsJson: Value(jsonEncode(j.tags)),
            clientUpdatedAt: Value(j.clientUpdatedAt),
            deletedAt: const Value(null),
            isDirty: const Value(true),
          ));
        } else {
          await into(journalEntriesTable)
              .insertOnConflictUpdate(_journalToCompanion(j));
        }
      }
    });
  }

  /// Counts total records waiting to be pushed to PocketBase.
  Future<int> countDirtyRecords() async {
    final h = await getDirtyHabits();
    final t = await getDirtyTemplates();
    final l = await getDirtyHabitLogs();
    final j = await getDirtyJournalEntries();
    return h.length + t.length + l.length + j.length;
  }

  /// Reassigns `owner = 'local'` rows to [newOwner] after first PocketBase sign-in.
  Future<void> adoptLocalOwner(String newOwner) async {
    await transaction(() async {
      await (update(habitsTable)..where((t) => t.owner.equals('local')))
          .write(HabitsTableCompanion(owner: Value(newOwner), isDirty: const Value(true)));
      await (update(promptTemplatesTable)..where((t) => t.owner.equals('local')))
          .write(PromptTemplatesTableCompanion(owner: Value(newOwner), isDirty: const Value(true)));
      await (update(habitLogsTable)..where((t) => t.owner.equals('local')))
          .write(HabitLogsTableCompanion(owner: Value(newOwner), isDirty: const Value(true)));
      await (update(journalEntriesTable)..where((t) => t.owner.equals('local')))
          .write(JournalEntriesTableCompanion(owner: Value(newOwner), isDirty: const Value(true)));
    });
  }

  // --- Mappers ---
  Habit _habitFromRow(HabitRow r) {
    final rawDays = jsonDecode(r.scheduleDaysJson);
    final days = rawDays is List
        ? rawDays.map((e) => (e as num).toInt()).toList()
        : const [1, 2, 3, 4, 5, 6, 7];
    return Habit(
      id: r.id,
      owner: r.owner,
      name: r.name,
      description: r.description,
      colorHex: r.colorHex,
      iconName: r.iconName,
      scheduleType: ScheduleType.fromDbValue(r.scheduleType),
      scheduleDays: days,
      targetPerWeek: r.targetPerWeek,
      startDate: r.startDate,
      archivedAt: r.archivedAt,
      sortOrder: r.sortOrder,
      reminderTime: r.reminderTime,
      clientUpdatedAt: r.clientUpdatedAt,
      deletedAt: r.deletedAt,
      isDirty: r.isDirty,
    );
  }

  HabitsTableCompanion _habitToCompanion(Habit h) => HabitsTableCompanion(
        id: Value(h.id),
        owner: Value(h.owner),
        name: Value(h.name),
        description: Value(h.description),
        colorHex: Value(h.colorHex),
        iconName: Value(h.iconName),
        scheduleType: Value(h.scheduleType.toDbValue()),
        scheduleDaysJson: Value(jsonEncode(h.scheduleDays)),
        targetPerWeek: Value(h.targetPerWeek),
        startDate: Value(h.startDate),
        archivedAt: Value(h.archivedAt),
        sortOrder: Value(h.sortOrder),
        reminderTime: Value(h.reminderTime),
        clientUpdatedAt: Value(h.clientUpdatedAt),
        deletedAt: Value(h.deletedAt),
        isDirty: Value(h.isDirty),
      );

  HabitLog _logFromRow(HabitLogRow r) => HabitLog(
        id: r.id,
        owner: r.owner,
        habitId: r.habitId,
        logDate: r.logDate,
        status: LogStatus.tryFromDbValue(r.status) ?? LogStatus.done,
        note: r.note,
        clientUpdatedAt: r.clientUpdatedAt,
        deletedAt: r.deletedAt,
        isDirty: r.isDirty,
      );

  HabitLogsTableCompanion _logToCompanion(HabitLog l) => HabitLogsTableCompanion(
        id: Value(l.id),
        owner: Value(l.owner),
        habitId: Value(l.habitId),
        logDate: Value(l.logDate),
        status: Value(l.status.toDbValue()),
        note: Value(l.note),
        clientUpdatedAt: Value(l.clientUpdatedAt),
        deletedAt: Value(l.deletedAt),
        isDirty: Value(l.isDirty),
      );

  PromptTemplate _templateFromRow(PromptTemplateRow r) {
    final decoded = jsonDecode(r.promptsJson);
    final prompts = decoded is List
        ? decoded
            .whereType<Map>()
            .map((m) => PromptField.fromJson(Map<String, dynamic>.from(m)))
            .toList()
        : <PromptField>[];
    return PromptTemplate(
      id: r.id,
      owner: r.owner,
      title: r.title,
      category: TemplateCategory.fromDbValue(r.category),
      prompts: prompts,
      isDefaultDaily: r.isDefaultDaily,
      sortOrder: r.sortOrder,
      archivedAt: r.archivedAt,
      clientUpdatedAt: r.clientUpdatedAt,
      deletedAt: r.deletedAt,
      isDirty: r.isDirty,
    );
  }

  PromptTemplatesTableCompanion _templateToCompanion(PromptTemplate t) =>
      PromptTemplatesTableCompanion(
        id: Value(t.id),
        owner: Value(t.owner),
        title: Value(t.title),
        category: Value(t.category.toDbValue()),
        promptsJson: Value(jsonEncode(t.prompts.map((p) => p.toJson()).toList())),
        isDefaultDaily: Value(t.isDefaultDaily),
        sortOrder: Value(t.sortOrder),
        archivedAt: Value(t.archivedAt),
        clientUpdatedAt: Value(t.clientUpdatedAt),
        deletedAt: Value(t.deletedAt),
        isDirty: Value(t.isDirty),
      );

  JournalEntry _journalFromRow(JournalEntryRow r) {
    final answersMap = <String, PromptAnswer>{};
    final decodedAnswers = jsonDecode(r.promptAnswersJson);
    if (decodedAnswers is Map) {
      decodedAnswers.forEach((k, v) {
        answersMap[k.toString()] = PromptAnswer.fromDynamic(v, k.toString());
      });
    }
    final decodedTags = jsonDecode(r.tagsJson);
    final tags = decodedTags is List
        ? decodedTags.map((e) => e.toString()).toList()
        : <String>[];
    return JournalEntry(
      id: r.id,
      owner: r.owner,
      entryDate: r.entryDate,
      templateId: r.templateId,
      promptAnswers: answersMap,
      bodyMarkdown: r.bodyMarkdown,
      tags: tags,
      clientUpdatedAt: r.clientUpdatedAt,
      deletedAt: r.deletedAt,
      isDirty: r.isDirty,
    );
  }

  JournalEntriesTableCompanion _journalToCompanion(JournalEntry j) =>
      JournalEntriesTableCompanion(
        id: Value(j.id),
        owner: Value(j.owner),
        entryDate: Value(j.entryDate),
        templateId: Value(j.templateId),
        promptAnswersJson: Value(
          jsonEncode(j.promptAnswers.map((k, v) => MapEntry(k, v.toJson()))),
        ),
        bodyMarkdown: Value(j.bodyMarkdown),
        tagsJson: Value(jsonEncode(j.tags)),
        clientUpdatedAt: Value(j.clientUpdatedAt),
        deletedAt: Value(j.deletedAt),
        isDirty: Value(j.isDirty),
      );
}
