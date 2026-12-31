import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/dates.dart';
import '../../domain/excel_exporter.dart';
import '../../domain/excel_importer.dart';
import '../../domain/ids.dart';
import '../../domain/models/domain_models.dart';
import '../../platform/app_lock_service.dart';
import '../../platform/app_updater.dart';
import '../../platform/home_widget_service.dart';
import '../../platform/notification_service.dart';
import '../db/app_database.dart';
import '../db/seed_data.dart';
import '../sync/sync_repository.dart';

class AppState {
  const AppState({
    this.isReady = false,
    this.habits = const [],
    this.logs = const [],
    this.templates = const [],
    this.journalEntries = const [],
    this.themeMode = ThemeMode.light,
    this.sync = const SyncAccountState(),
    this.eveningReminderEnabled = false,
    this.eveningReminderTime = '20:30',
    this.appLockEnabled = false,
    this.appLockTimeoutMinutes = 5,
    this.hasAppLockPin = false,
    this.isLocked = false,
    this.showJournalSplitPane = false,
    this.updateRepo = '',
    this.autoCheckUpdates = true,
    this.appVersion = const AppVersionInfo(
      versionName: AppUpdater.fallbackVersionName,
      versionCode: AppUpdater.fallbackVersionCode,
    ),
    this.availableUpdate,
    this.errorMessage,
  });

  final bool isReady;
  final List<Habit> habits;
  final List<HabitLog> logs;
  final List<PromptTemplate> templates;
  final List<JournalEntry> journalEntries;
  final ThemeMode themeMode;
  final SyncAccountState sync;
  final bool eveningReminderEnabled;
  final String eveningReminderTime;
  final bool appLockEnabled;
  final int appLockTimeoutMinutes;
  final bool hasAppLockPin;
  final bool isLocked;
  final bool showJournalSplitPane;
  final String updateRepo;
  final bool autoCheckUpdates;
  final AppVersionInfo appVersion;
  final ReleaseInfo? availableUpdate;
  final String? errorMessage;

  List<Habit> get activeHabits =>
      habits.where((h) => !h.isDeleted && !h.isArchived).toList()
        ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

  List<Habit> get allVisibleHabits =>
      habits.where((h) => !h.isDeleted).toList()
        ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

  List<PromptTemplate> get activeTemplates =>
      templates.where((t) => !t.isDeleted && !t.isArchived).toList()
        ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

  Habit? findHabitByIdOrPrefix(String idOrPrefix) {
    for (final h in habits) {
      if (h.isDeleted) continue;
      if (h.id == idOrPrefix || h.id.startsWith(idOrPrefix)) return h;
    }
    return null;
  }

  Map<String, HabitLog> logsForHabit(String habitId) {
    final map = <String, HabitLog>{};
    for (final l in logs) {
      if (l.habitId == habitId && !l.isDeleted) {
        map[l.logDate] = l;
      }
    }
    return map;
  }

  JournalEntry? journalForDate(String dateKey) {
    for (final j in journalEntries) {
      if (j.entryDate == dateKey && !j.isDeleted) return j;
    }
    return null;
  }

  String get currentOwner => sync.userId ?? 'local';

  AppState copyWith({
    bool? isReady,
    List<Habit>? habits,
    List<HabitLog>? logs,
    List<PromptTemplate>? templates,
    List<JournalEntry>? journalEntries,
    ThemeMode? themeMode,
    SyncAccountState? sync,
    bool? eveningReminderEnabled,
    String? eveningReminderTime,
    bool? appLockEnabled,
    int? appLockTimeoutMinutes,
    bool? hasAppLockPin,
    bool? isLocked,
    bool? showJournalSplitPane,
    String? updateRepo,
    bool? autoCheckUpdates,
    AppVersionInfo? appVersion,
    ReleaseInfo? availableUpdate,
    bool clearAvailableUpdate = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AppState(
      isReady: isReady ?? this.isReady,
      habits: habits ?? this.habits,
      logs: logs ?? this.logs,
      templates: templates ?? this.templates,
      journalEntries: journalEntries ?? this.journalEntries,
      themeMode: themeMode ?? this.themeMode,
      sync: sync ?? this.sync,
      eveningReminderEnabled:
          eveningReminderEnabled ?? this.eveningReminderEnabled,
      eveningReminderTime: eveningReminderTime ?? this.eveningReminderTime,
      appLockEnabled: appLockEnabled ?? this.appLockEnabled,
      appLockTimeoutMinutes:
          appLockTimeoutMinutes ?? this.appLockTimeoutMinutes,
      hasAppLockPin: hasAppLockPin ?? this.hasAppLockPin,
      isLocked: isLocked ?? this.isLocked,
      showJournalSplitPane: showJournalSplitPane ?? this.showJournalSplitPane,
      updateRepo: updateRepo ?? this.updateRepo,
      autoCheckUpdates: autoCheckUpdates ?? this.autoCheckUpdates,
      appVersion: appVersion ?? this.appVersion,
      availableUpdate: clearAvailableUpdate
          ? null
          : (availableUpdate ?? this.availableUpdate),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final syncRepositoryProvider = Provider<SyncRepository>((ref) {
  return SyncRepository(ref.watch(appDatabaseProvider));
});

final appControllerProvider =
    NotifierProvider<AppController, AppState>(AppController.new);

class AppController extends Notifier<AppState> {
  Timer? _syncDebounce;

  static const _metaTheme = 'pref_theme_mode';
  static const _metaEveningEnabled = 'pref_evening_enabled';
  static const _metaEveningTime = 'pref_evening_time';
  static const _metaLockEnabled = 'pref_lock_enabled';
  static const _metaLockTimeout = 'pref_lock_timeout_min';
  static const _metaSplitPane = 'pref_split_pane';
  static const _metaUpdateRepo = 'pref_update_repo';
  static const _metaUpdateAutoCheck = 'pref_update_auto_check';

  AppDatabase get _db => ref.read(appDatabaseProvider);
  SyncRepository get _sync => ref.read(syncRepositoryProvider);

  @override
  AppState build() {
    ref.onDispose(() => _syncDebounce?.cancel());
    final bundle = SeedData.buildDefaultBundle();
    Future.microtask(initialize);
    return AppState(
      isReady: true,
      habits: bundle.habits,
      logs: bundle.logs,
      templates: bundle.templates,
      journalEntries: bundle.journals,
    );
  }

  Future<void> initialize() async {
    try {
      await SeedData.ensureSeeded(_db);
      final habits = await _db.getAllHabits();
      final logs = await _db.getAllHabitLogs();
      final templates = await _db.getAllTemplates();
      final journals = await _db.getAllJournalEntries();
      final syncState = await _sync.loadState();

      final themeRaw = await _db.getMeta(_metaTheme);
      final themeMode = switch (themeRaw) {
        'dark' => ThemeMode.dark,
        'system' => ThemeMode.system,
        _ => ThemeMode.light,
      };
      final eveningEnabled = (await _db.getMeta(_metaEveningEnabled)) == 'true';
      final eveningTime = await _db.getMeta(_metaEveningTime) ?? '20:30';
      final lockEnabled = (await _db.getMeta(_metaLockEnabled)) == 'true';
      final lockTimeout =
          int.tryParse(await _db.getMeta(_metaLockTimeout) ?? '5') ?? 5;
      final hasPin = await AppLockService.hasPin();
      final splitPane = (await _db.getMeta(_metaSplitPane)) == 'true';
      final updateRepo = await _db.getMeta(_metaUpdateRepo) ?? '';
      final autoCheckUpdates =
          (await _db.getMeta(_metaUpdateAutoCheck)) != 'false';
      final appVersion = await AppUpdater.getAppInfo();

      state = AppState(
        isReady: true,
        habits: habits,
        logs: logs,
        templates: templates,
        journalEntries: journals,
        themeMode: themeMode,
        sync: syncState,
        eveningReminderEnabled: eveningEnabled,
        eveningReminderTime: eveningTime,
        appLockEnabled: lockEnabled,
        appLockTimeoutMinutes: lockTimeout,
        hasAppLockPin: hasPin,
        isLocked: lockEnabled && AppLockService.isSupported,
        showJournalSplitPane: splitPane,
        updateRepo: updateRepo,
        autoCheckUpdates: autoCheckUpdates,
        appVersion: appVersion,
      );

      await HomeWidgetService.syncTodaySummary(habits: habits, logs: logs);
      if (syncState.isSignedIn) {
        unawaited(syncNow(silent: true));
      }
      if (AppUpdater.isSupported &&
          autoCheckUpdates &&
          AppUpdater.isValidRepoSlug(updateRepo)) {
        unawaited(checkForAppUpdates(silent: true));
      }
    } catch (e) {
      state = state.copyWith(isReady: true, errorMessage: e.toString());
    }
  }

  Future<void> reloadFromDb() async {
    final habits = await _db.getAllHabits();
    final logs = await _db.getAllHabitLogs();
    final templates = await _db.getAllTemplates();
    final journals = await _db.getAllJournalEntries();
    final dirty = await _db.countDirtyRecords();
    state = state.copyWith(
      habits: habits,
      logs: logs,
      templates: templates,
      journalEntries: journals,
      sync: state.sync.copyWith(pendingDirtyCount: dirty),
    );
    await HomeWidgetService.syncTodaySummary(habits: habits, logs: logs);
  }

  void _scheduleAutoSync() {
    if (!state.sync.isSignedIn) return;
    _syncDebounce?.cancel();
    _syncDebounce = Timer(const Duration(seconds: 3), () {
      unawaited(syncNow(silent: true));
    });
  }

  // --- Habits ---
  Future<Habit> createHabit({
    required String name,
    String description = '',
    String colorHex = '#1976D2',
    String iconName = 'check_circle',
    ScheduleType scheduleType = ScheduleType.daily,
    List<int> scheduleDays = const [1, 2, 3, 4, 5, 6, 7],
    int targetPerWeek = 7,
    String? startDate,
    String? reminderTime,
  }) async {
    final habit = Habit(
      id: IdGenerator.newId(),
      owner: state.currentOwner,
      name: name.trim(),
      description: description.trim(),
      colorHex: colorHex,
      iconName: iconName,
      scheduleType: scheduleType,
      scheduleDays: scheduleDays,
      targetPerWeek: targetPerWeek,
      startDate: startDate ?? LocalDate.todayKey(),
      sortOrder: state.habits.length,
      reminderTime: reminderTime,
      clientUpdatedAt: LocalDate.nowUtcIso(),
      isDirty: true,
    );
    await _db.upsertHabit(habit);
    await reloadFromDb();
    await NotificationService.rescheduleHabitReminders(state.habits);
    _scheduleAutoSync();
    return habit;
  }

  Future<void> updateHabit(Habit updated) async {
    final dirty = updated.copyWith(
      clientUpdatedAt: LocalDate.nowUtcIso(),
      isDirty: true,
    );
    await _db.upsertHabit(dirty);
    await reloadFromDb();
    await NotificationService.rescheduleHabitReminders(state.habits);
    _scheduleAutoSync();
  }

  Future<void> archiveHabit(String habitId, {required bool archive}) async {
    final h = state.findHabitByIdOrPrefix(habitId);
    if (h == null) return;
    await updateHabit(
      archive
          ? h.copyWith(archivedAt: LocalDate.nowUtcIso())
          : h.copyWith(clearArchivedAt: true),
    );
  }

  Future<void> deleteHabit(String habitId) async {
    await _db.softDeleteHabit(habitId);
    await reloadFromDb();
    await NotificationService.rescheduleHabitReminders(state.habits);
    _scheduleAutoSync();
  }

  // --- Habit Logs ---
  /// Cycles a cell status: empty/missed -> done -> skip -> missed.
  Future<void> cycleLogStatus(String habitId, String dateKey) async {
    final existing = await _db.findLogByUnique(
      state.currentOwner,
      habitId,
      dateKey,
    );
    LogStatus next;
    if (existing == null || existing.isDeleted) {
      next = LogStatus.done;
    } else {
      switch (existing.status) {
        case LogStatus.done:
          next = LogStatus.skip;
        case LogStatus.skip:
          next = LogStatus.missed;
        case LogStatus.missed:
          next = LogStatus.done;
      }
    }
    await setLog(
      habitId: habitId,
      dateKey: dateKey,
      status: next,
      note: existing?.note ?? '',
    );
  }

  /// Binary check/uncheck matching Beaver's quick toggle (empty/missed <-> done).
  Future<void> toggleDone(String habitId, String dateKey) async {
    final existing = await _db.findLogByUnique(
      state.currentOwner,
      habitId,
      dateKey,
    );
    final next = (existing != null &&
            !existing.isDeleted &&
            existing.status == LogStatus.done)
        ? LogStatus.missed
        : LogStatus.done;
    await setLog(
      habitId: habitId,
      dateKey: dateKey,
      status: next,
      note: existing?.note ?? '',
    );
  }

  Future<void> setLog({
    required String habitId,
    required String dateKey,
    required LogStatus status,
    String? note,
  }) async {
    final existing = await _db.findLogByUnique(
      state.currentOwner,
      habitId,
      dateKey,
    );
    final nowIso = LocalDate.nowUtcIso();
    final updated = HabitLog(
      id: existing?.id ?? IdGenerator.newId(),
      owner: state.currentOwner,
      habitId: habitId,
      logDate: dateKey,
      status: status,
      note: note ?? existing?.note ?? '',
      clientUpdatedAt: nowIso,
      deletedAt: null,
      isDirty: true,
    );
    await _db.upsertHabitLog(updated);
    await reloadFromDb();
    _scheduleAutoSync();
  }

  // --- Prompt Templates ---
  Future<PromptTemplate> saveTemplate(PromptTemplate tpl) async {
    final dirty = tpl.copyWith(
      owner: state.currentOwner,
      clientUpdatedAt: LocalDate.nowUtcIso(),
      isDirty: true,
    );
    await _db.upsertTemplate(dirty);
    await reloadFromDb();
    _scheduleAutoSync();
    return dirty;
  }

  Future<void> reorderTemplates(int oldIndex, int newIndex) async {
    final list = List<PromptTemplate>.from(state.activeTemplates);
    final item = list.removeAt(oldIndex);
    list.insert(newIndex, item);
    final nowIso = LocalDate.nowUtcIso();
    for (var i = 0; i < list.length; i++) {
      await _db.upsertTemplate(
        list[i].copyWith(sortOrder: i, clientUpdatedAt: nowIso, isDirty: true),
      );
    }
    await reloadFromDb();
    _scheduleAutoSync();
  }

  Future<void> archiveTemplate(String id, {required bool archive}) async {
    final tpl = state.templates.where((t) => t.id == id).firstOrNull;
    if (tpl == null) return;
    await saveTemplate(
      archive
          ? tpl.copyWith(archivedAt: LocalDate.nowUtcIso())
          : tpl.copyWith(clearArchivedAt: true),
    );
  }

  // --- Journal Entries ---
  Future<JournalEntry> saveJournalEntry({
    required String dateKey,
    String? templateId,
    required Map<String, PromptAnswer> promptAnswers,
    required String bodyMarkdown,
    required List<String> tags,
  }) async {
    final existing = await _db.findJournalByDate(state.currentOwner, dateKey);
    final entry = JournalEntry(
      id: existing?.id ?? IdGenerator.newId(),
      owner: state.currentOwner,
      entryDate: dateKey,
      templateId: templateId ?? existing?.templateId,
      promptAnswers: promptAnswers,
      bodyMarkdown: bodyMarkdown,
      tags: tags,
      clientUpdatedAt: LocalDate.nowUtcIso(),
      deletedAt: null,
      isDirty: true,
    );
    await _db.upsertJournalEntry(entry);
    await reloadFromDb();
    _scheduleAutoSync();
    return entry;
  }

  // --- Import / Restore ---
  Future<void> commitImportPlan(ImportPlan plan) async {
    await _db.commitImportTransaction(
      newHabits: plan.newHabits,
      logs: plan.logs,
      journals: plan.journalEntries,
    );
    await reloadFromDb();
    _scheduleAutoSync();
  }

  Future<void> restoreJsonSnapshot(String jsonText) async {
    final snapshot = ExcelExporter.parseJsonSnapshot(jsonText);
    final owner = state.currentOwner;
    final nowIso = LocalDate.nowUtcIso();
    await _db.commitImportTransaction(
      newHabits: snapshot.habits
          .map((h) => h.copyWith(owner: owner, clientUpdatedAt: nowIso, isDirty: true))
          .toList(),
      templates: snapshot.promptTemplates
          .map((t) => t.copyWith(owner: owner, clientUpdatedAt: nowIso, isDirty: true))
          .toList(),
      logs: snapshot.habitLogs
          .map((l) => l.copyWith(owner: owner, clientUpdatedAt: nowIso, isDirty: true))
          .toList(),
      journals: snapshot.journalEntries
          .map((j) => j.copyWith(owner: owner, clientUpdatedAt: nowIso, isDirty: true))
          .toList(),
    );
    await reloadFromDb();
    _scheduleAutoSync();
  }

  // --- PocketBase Sync ---
  Future<String?> signInPocketBase({
    required String serverUrl,
    required String email,
    required String password,
  }) async {
    try {
      final updated = await _sync.signIn(
        serverUrl: serverUrl,
        email: email,
        password: password,
      );
      state = state.copyWith(sync: updated.copyWith(clearError: true));
      await reloadFromDb();
      await syncNow(silent: true);
      return null;
    } catch (e) {
      state = state.copyWith(sync: state.sync.copyWith(lastError: e.toString()));
      return e.toString();
    }
  }

  Future<void> signOutPocketBase() async {
    final updated = await _sync.signOut();
    state = state.copyWith(sync: updated);
  }

  Future<SyncResult> syncNow({bool silent = false}) async {
    state = state.copyWith(sync: state.sync.copyWith(isSyncing: true, clearError: true));
    final res = await _sync.syncNow();
    final reloaded = await _sync.loadState();
    state = state.copyWith(
      sync: reloaded.copyWith(
        isSyncing: false,
        lastError: res.success ? null : res.errorMessage,
        clearError: res.success,
      ),
    );
    if (res.success) {
      await reloadFromDb();
    }
    return res;
  }

  // --- Preferences ---
  Future<void> setThemeMode(ThemeMode mode) async {
    final raw = switch (mode) {
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
      ThemeMode.light => 'light',
    };
    await _db.setMeta(_metaTheme, raw);
    state = state.copyWith(themeMode: mode);
  }

  Future<void> toggleJournalSplitPane() async {
    final next = !state.showJournalSplitPane;
    await _db.setMeta(_metaSplitPane, next.toString());
    state = state.copyWith(showJournalSplitPane: next);
  }

  Future<void> setEveningReminder({
    required bool enabled,
    required String hhMm,
  }) async {
    await _db.setMeta(_metaEveningEnabled, enabled.toString());
    await _db.setMeta(_metaEveningTime, hhMm);
    state = state.copyWith(
      eveningReminderEnabled: enabled,
      eveningReminderTime: hhMm,
    );
    if (enabled) {
      await NotificationService.requestPermissions();
    }
    await NotificationService.scheduleEveningCheckIn(
      enabled: enabled,
      hhMm: hhMm,
    );
  }

  Future<void> setAppLock({required bool enabled, int? timeoutMinutes}) async {
    final timeout = timeoutMinutes ?? state.appLockTimeoutMinutes;
    await _db.setMeta(_metaLockEnabled, enabled.toString());
    await _db.setMeta(_metaLockTimeout, timeout.toString());
    state = state.copyWith(
      appLockEnabled: enabled,
      appLockTimeoutMinutes: timeout,
      isLocked: false,
    );
  }

  Future<void> setAppLockPin(String pin) async {
    await AppLockService.setPin(pin);
    state = state.copyWith(hasAppLockPin: true);
  }

  Future<void> clearAppLockPin() async {
    await AppLockService.clearPin();
    state = state.copyWith(hasAppLockPin: false);
  }

  Future<bool> unlockApp({String? pin}) async {
    if (pin != null && pin.isNotEmpty) {
      final ok = await AppLockService.verifyPin(pin);
      if (ok) state = state.copyWith(isLocked: false);
      return ok;
    }
    final ok = await AppLockService.authenticate();
    if (ok) state = state.copyWith(isLocked: false);
    return ok;
  }

  void lockIfEnabled() {
    if (state.appLockEnabled && AppLockService.isSupported) {
      state = state.copyWith(isLocked: true);
    }
  }

  // --- App Updates (GitHub Releases, Android) ---
  Future<void> setUpdateSettings({
    required String repo,
    required bool autoCheck,
  }) async {
    final trimmed = repo.trim();
    await _db.setMeta(_metaUpdateRepo, trimmed);
    await _db.setMeta(_metaUpdateAutoCheck, autoCheck.toString());
    state = state.copyWith(
      updateRepo: trimmed,
      autoCheckUpdates: autoCheck,
      clearAvailableUpdate: trimmed != state.updateRepo,
    );
  }

  void dismissAvailableUpdate() {
    state = state.copyWith(clearAvailableUpdate: true);
  }

  Future<UpdateCheckResult?> checkForAppUpdates({
    String? repoOverride,
    bool silent = false,
  }) async {
    final repo = (repoOverride ?? state.updateRepo).trim();
    if (!AppUpdater.isSupported) return null;
    try {
      final result = await AppUpdater.checkLatestRelease(repo);
      if (repo != state.updateRepo) {
        await _db.setMeta(_metaUpdateRepo, repo);
      }
      state = state.copyWith(
        updateRepo: repo,
        appVersion: result.current,
        availableUpdate: result.isUpdateAvailable ? result.latest : null,
        clearAvailableUpdate: !result.isUpdateAvailable,
      );
      return result;
    } catch (_) {
      if (silent) return null;
      rethrow;
    }
  }
}
