/// Pure Dart domain models with zero Flutter imports.
library;

enum ScheduleType {
  daily,
  weekdays,
  specificDays,
  timesPerWeek;

  String toDbValue() {
    switch (this) {
      case ScheduleType.daily:
        return 'daily';
      case ScheduleType.weekdays:
        return 'weekdays';
      case ScheduleType.specificDays:
        return 'specific_days';
      case ScheduleType.timesPerWeek:
        return 'times_per_week';
    }
  }

  static ScheduleType fromDbValue(String raw) {
    switch (raw) {
      case 'weekdays':
        return ScheduleType.weekdays;
      case 'specific_days':
        return ScheduleType.specificDays;
      case 'times_per_week':
        return ScheduleType.timesPerWeek;
      case 'daily':
      default:
        return ScheduleType.daily;
    }
  }

  String get label {
    switch (this) {
      case ScheduleType.daily:
        return 'Daily';
      case ScheduleType.weekdays:
        return 'Weekdays';
      case ScheduleType.specificDays:
        return 'Specific days';
      case ScheduleType.timesPerWeek:
        return 'Times per week';
    }
  }
}

enum LogStatus {
  done,
  missed,
  skip;

  String toDbValue() => name;

  static LogStatus? tryFromDbValue(String? raw) {
    switch (raw) {
      case 'done':
        return LogStatus.done;
      case 'missed':
        return LogStatus.missed;
      case 'skip':
        return LogStatus.skip;
      default:
        return null;
    }
  }
}

/// Computed status for a habit on a calendar date (including implicit states).
enum EffectiveDayStatus {
  done,
  missed,
  skip,
  pending,
  notDue,
}

enum TemplateCategory {
  morning,
  evening,
  weekly,
  custom;

  String toDbValue() => name;

  static TemplateCategory fromDbValue(String? raw) {
    switch (raw) {
      case 'morning':
        return TemplateCategory.morning;
      case 'evening':
        return TemplateCategory.evening;
      case 'weekly':
        return TemplateCategory.weekly;
      case 'custom':
      default:
        return TemplateCategory.custom;
    }
  }

  String get label {
    switch (this) {
      case TemplateCategory.morning:
        return 'Morning';
      case TemplateCategory.evening:
        return 'Evening';
      case TemplateCategory.weekly:
        return 'Weekly';
      case TemplateCategory.custom:
        return 'Custom';
    }
  }
}

class Habit {
  const Habit({
    required this.id,
    required this.owner,
    required this.name,
    this.description = '',
    this.colorHex = '#1976D2',
    this.iconName = 'check_circle',
    this.scheduleType = ScheduleType.daily,
    this.scheduleDays = const [1, 2, 3, 4, 5, 6, 7],
    this.targetPerWeek = 7,
    required this.startDate,
    this.archivedAt,
    this.sortOrder = 0,
    this.reminderTime,
    required this.clientUpdatedAt,
    this.deletedAt,
    this.isDirty = true,
  });

  final String id;
  final String owner;
  final String name;
  final String description;
  final String colorHex;
  final String iconName;
  final ScheduleType scheduleType;
  final List<int> scheduleDays; // ISO weekdays 1..7
  final int targetPerWeek; // 1..7
  final String startDate; // YYYY-MM-DD
  final String? archivedAt;
  final int sortOrder;
  final String? reminderTime; // HH:mm local
  final String clientUpdatedAt;
  final String? deletedAt;
  final bool isDirty;

  bool get isArchived => archivedAt != null && archivedAt!.isNotEmpty;
  bool get isDeleted => deletedAt != null && deletedAt!.isNotEmpty;

  Habit copyWith({
    String? name,
    String? description,
    String? colorHex,
    String? iconName,
    ScheduleType? scheduleType,
    List<int>? scheduleDays,
    int? targetPerWeek,
    String? startDate,
    String? archivedAt,
    bool clearArchivedAt = false,
    int? sortOrder,
    String? reminderTime,
    bool clearReminderTime = false,
    String? clientUpdatedAt,
    String? deletedAt,
    bool clearDeletedAt = false,
    bool? isDirty,
    String? owner,
  }) {
    return Habit(
      id: id,
      owner: owner ?? this.owner,
      name: name ?? this.name,
      description: description ?? this.description,
      colorHex: colorHex ?? this.colorHex,
      iconName: iconName ?? this.iconName,
      scheduleType: scheduleType ?? this.scheduleType,
      scheduleDays: scheduleDays ?? this.scheduleDays,
      targetPerWeek: targetPerWeek ?? this.targetPerWeek,
      startDate: startDate ?? this.startDate,
      archivedAt: clearArchivedAt ? null : (archivedAt ?? this.archivedAt),
      sortOrder: sortOrder ?? this.sortOrder,
      reminderTime:
          clearReminderTime ? null : (reminderTime ?? this.reminderTime),
      clientUpdatedAt: clientUpdatedAt ?? this.clientUpdatedAt,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
      isDirty: isDirty ?? this.isDirty,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'owner': owner,
        'name': name,
        'description': description,
        'color_hex': colorHex,
        'icon_name': iconName,
        'schedule_type': scheduleType.toDbValue(),
        'schedule_days': scheduleDays,
        'target_per_week': targetPerWeek,
        'start_date': startDate,
        'archived_at': archivedAt,
        'sort_order': sortOrder,
        'reminder_time': reminderTime,
        'client_updated_at': clientUpdatedAt,
        'deleted_at': deletedAt,
      };

  static Habit fromJson(Map<String, dynamic> json) {
    final daysRaw = json['schedule_days'];
    final days = daysRaw is List
        ? daysRaw.map((e) => (e as num).toInt()).toList()
        : const [1, 2, 3, 4, 5, 6, 7];
    return Habit(
      id: json['id'] as String,
      owner: (json['owner'] as String?) ?? 'local',
      name: (json['name'] as String?) ?? '',
      description: (json['description'] as String?) ?? '',
      colorHex: (json['color_hex'] as String?) ?? '#1976D2',
      iconName: (json['icon_name'] as String?) ?? 'check_circle',
      scheduleType: ScheduleType.fromDbValue(
        (json['schedule_type'] as String?) ?? 'daily',
      ),
      scheduleDays: days,
      targetPerWeek: ((json['target_per_week'] as num?) ?? 7).toInt(),
      startDate: (json['start_date'] as String?) ?? '2026-01-01',
      archivedAt: _nullableNonEmpty(json['archived_at'] as String?),
      sortOrder: ((json['sort_order'] as num?) ?? 0).toInt(),
      reminderTime: _nullableNonEmpty(json['reminder_time'] as String?),
      clientUpdatedAt: (json['client_updated_at'] as String?) ??
          DateTime.now().toUtc().toIso8601String(),
      deletedAt: _nullableNonEmpty(json['deleted_at'] as String?),
      isDirty: false,
    );
  }
}

class HabitLog {
  const HabitLog({
    required this.id,
    required this.owner,
    required this.habitId,
    required this.logDate,
    required this.status,
    this.note = '',
    required this.clientUpdatedAt,
    this.deletedAt,
    this.isDirty = true,
  });

  final String id;
  final String owner;
  final String habitId;
  final String logDate; // YYYY-MM-DD local
  final LogStatus status;
  final String note;
  final String clientUpdatedAt;
  final String? deletedAt;
  final bool isDirty;

  bool get isDeleted => deletedAt != null && deletedAt!.isNotEmpty;

  HabitLog copyWith({
    LogStatus? status,
    String? note,
    String? clientUpdatedAt,
    String? deletedAt,
    bool clearDeletedAt = false,
    bool? isDirty,
    String? owner,
  }) {
    return HabitLog(
      id: id,
      owner: owner ?? this.owner,
      habitId: habitId,
      logDate: logDate,
      status: status ?? this.status,
      note: note ?? this.note,
      clientUpdatedAt: clientUpdatedAt ?? this.clientUpdatedAt,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
      isDirty: isDirty ?? this.isDirty,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'owner': owner,
        'habit_id': habitId,
        'log_date': logDate,
        'status': status.toDbValue(),
        'note': note,
        'client_updated_at': clientUpdatedAt,
        'deleted_at': deletedAt,
      };

  static HabitLog fromJson(Map<String, dynamic> json) => HabitLog(
        id: json['id'] as String,
        owner: (json['owner'] as String?) ?? 'local',
        habitId: json['habit_id'] as String,
        logDate: json['log_date'] as String,
        status: LogStatus.tryFromDbValue(json['status'] as String?) ??
            LogStatus.done,
        note: (json['note'] as String?) ?? '',
        clientUpdatedAt: (json['client_updated_at'] as String?) ??
            DateTime.now().toUtc().toIso8601String(),
        deletedAt: _nullableNonEmpty(json['deleted_at'] as String?),
        isDirty: false,
      );
}

class PromptField {
  const PromptField({
    required this.id,
    required this.label,
    this.placeholder = '',
  });

  final String id;
  final String label;
  final String placeholder;

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'placeholder': placeholder,
      };

  static PromptField fromJson(Map<String, dynamic> json) => PromptField(
        id: (json['id'] as String?) ?? 'p1',
        label: (json['label'] as String?) ?? 'Prompt',
        placeholder: (json['placeholder'] as String?) ?? '',
      );
}

class PromptTemplate {
  const PromptTemplate({
    required this.id,
    required this.owner,
    required this.title,
    this.category = TemplateCategory.custom,
    this.prompts = const [],
    this.isDefaultDaily = false,
    this.sortOrder = 0,
    this.archivedAt,
    required this.clientUpdatedAt,
    this.deletedAt,
    this.isDirty = true,
  });

  final String id;
  final String owner;
  final String title;
  final TemplateCategory category;
  final List<PromptField> prompts;
  final bool isDefaultDaily;
  final int sortOrder;
  final String? archivedAt;
  final String clientUpdatedAt;
  final String? deletedAt;
  final bool isDirty;

  bool get isArchived => archivedAt != null && archivedAt!.isNotEmpty;
  bool get isDeleted => deletedAt != null && deletedAt!.isNotEmpty;

  PromptTemplate copyWith({
    String? title,
    TemplateCategory? category,
    List<PromptField>? prompts,
    bool? isDefaultDaily,
    int? sortOrder,
    String? archivedAt,
    bool clearArchivedAt = false,
    String? clientUpdatedAt,
    String? deletedAt,
    bool clearDeletedAt = false,
    bool? isDirty,
    String? owner,
  }) {
    return PromptTemplate(
      id: id,
      owner: owner ?? this.owner,
      title: title ?? this.title,
      category: category ?? this.category,
      prompts: prompts ?? this.prompts,
      isDefaultDaily: isDefaultDaily ?? this.isDefaultDaily,
      sortOrder: sortOrder ?? this.sortOrder,
      archivedAt: clearArchivedAt ? null : (archivedAt ?? this.archivedAt),
      clientUpdatedAt: clientUpdatedAt ?? this.clientUpdatedAt,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
      isDirty: isDirty ?? this.isDirty,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'owner': owner,
        'title': title,
        'category': category.toDbValue(),
        'prompts_json': prompts.map((p) => p.toJson()).toList(),
        'is_default_daily': isDefaultDaily,
        'sort_order': sortOrder,
        'archived_at': archivedAt,
        'client_updated_at': clientUpdatedAt,
        'deleted_at': deletedAt,
      };

  static PromptTemplate fromJson(Map<String, dynamic> json) {
    final rawPrompts = json['prompts_json'];
    final prompts = rawPrompts is List
        ? rawPrompts
            .whereType<Map>()
            .map((m) => PromptField.fromJson(Map<String, dynamic>.from(m)))
            .toList()
        : <PromptField>[];
    return PromptTemplate(
      id: json['id'] as String,
      owner: (json['owner'] as String?) ?? 'local',
      title: (json['title'] as String?) ?? 'Template',
      category: TemplateCategory.fromDbValue(json['category'] as String?),
      prompts: prompts,
      isDefaultDaily: (json['is_default_daily'] as bool?) ?? false,
      sortOrder: ((json['sort_order'] as num?) ?? 0).toInt(),
      archivedAt: _nullableNonEmpty(json['archived_at'] as String?),
      clientUpdatedAt: (json['client_updated_at'] as String?) ??
          DateTime.now().toUtc().toIso8601String(),
      deletedAt: _nullableNonEmpty(json['deleted_at'] as String?),
      isDirty: false,
    );
  }
}

/// Snapshot of a prompt answer so editing a template never orphans past answers.
class PromptAnswer {
  const PromptAnswer({
    required this.label,
    required this.answer,
  });

  final String label;
  final String answer;

  Map<String, dynamic> toJson() => {
        'label': label,
        'answer': answer,
      };

  static PromptAnswer fromDynamic(dynamic raw, String fallbackLabel) {
    if (raw is Map) {
      return PromptAnswer(
        label: (raw['label'] as String?) ?? fallbackLabel,
        answer: (raw['answer'] as String?) ?? '',
      );
    }
    return PromptAnswer(label: fallbackLabel, answer: raw?.toString() ?? '');
  }
}

class JournalEntry {
  const JournalEntry({
    required this.id,
    required this.owner,
    required this.entryDate,
    this.templateId,
    this.promptAnswers = const {},
    this.bodyMarkdown = '',
    this.tags = const [],
    required this.clientUpdatedAt,
    this.deletedAt,
    this.isDirty = true,
  });

  final String id;
  final String owner;
  final String entryDate; // YYYY-MM-DD local
  final String? templateId;
  final Map<String, PromptAnswer> promptAnswers;
  final String bodyMarkdown;
  final List<String> tags;
  final String clientUpdatedAt;
  final String? deletedAt;
  final bool isDirty;

  bool get isDeleted => deletedAt != null && deletedAt!.isNotEmpty;

  bool get isEmpty =>
      bodyMarkdown.trim().isEmpty &&
      promptAnswers.values.every((v) => v.answer.trim().isEmpty);

  JournalEntry copyWith({
    String? templateId,
    bool clearTemplateId = false,
    Map<String, PromptAnswer>? promptAnswers,
    String? bodyMarkdown,
    List<String>? tags,
    String? clientUpdatedAt,
    String? deletedAt,
    bool clearDeletedAt = false,
    bool? isDirty,
    String? owner,
  }) {
    return JournalEntry(
      id: id,
      owner: owner ?? this.owner,
      entryDate: entryDate,
      templateId: clearTemplateId ? null : (templateId ?? this.templateId),
      promptAnswers: promptAnswers ?? this.promptAnswers,
      bodyMarkdown: bodyMarkdown ?? this.bodyMarkdown,
      tags: tags ?? this.tags,
      clientUpdatedAt: clientUpdatedAt ?? this.clientUpdatedAt,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
      isDirty: isDirty ?? this.isDirty,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'owner': owner,
        'entry_date': entryDate,
        'template_id': templateId,
        'prompt_answers_json':
            promptAnswers.map((k, v) => MapEntry(k, v.toJson())),
        'body_markdown': bodyMarkdown,
        'tags_json': tags,
        'client_updated_at': clientUpdatedAt,
        'deleted_at': deletedAt,
      };

  static JournalEntry fromJson(Map<String, dynamic> json) {
    final answersRaw = json['prompt_answers_json'];
    final answers = <String, PromptAnswer>{};
    if (answersRaw is Map) {
      answersRaw.forEach((k, v) {
        final key = k.toString();
        answers[key] = PromptAnswer.fromDynamic(v, key);
      });
    }
    final tagsRaw = json['tags_json'];
    final tags = tagsRaw is List
        ? tagsRaw.map((e) => e.toString()).where((e) => e.isNotEmpty).toList()
        : <String>[];
    return JournalEntry(
      id: json['id'] as String,
      owner: (json['owner'] as String?) ?? 'local',
      entryDate: json['entry_date'] as String,
      templateId: _nullableNonEmpty(json['template_id'] as String?),
      promptAnswers: answers,
      bodyMarkdown: (json['body_markdown'] as String?) ?? '',
      tags: tags,
      clientUpdatedAt: (json['client_updated_at'] as String?) ??
          DateTime.now().toUtc().toIso8601String(),
      deletedAt: _nullableNonEmpty(json['deleted_at'] as String?),
      isDirty: false,
    );
  }
}

class HabitStats {
  const HabitStats({
    required this.habitId,
    required this.habitName,
    required this.dueDays,
    required this.doneCount,
    required this.skippedCount,
    required this.missedCount,
    required this.activeStreak,
    required this.longestStreak,
    required this.completionRate,
  });

  final String habitId;
  final String habitName;
  final int dueDays;
  final int doneCount;
  final int skippedCount;
  final int missedCount;
  final int activeStreak;
  final int longestStreak;
  /// `null` when `done + missed == 0` (displayed as `—`).
  final double? completionRate;
}

class CompletionPoint {
  const CompletionPoint({
    required this.label,
    required this.dateKey,
    required this.done,
    required this.missed,
    required this.skipped,
    this.rate,
  });

  final String label;
  final String dateKey;
  final int done;
  final int missed;
  final int skipped;
  final double? rate;
}

class WeekdayBreakdown {
  const WeekdayBreakdown({
    required this.isoWeekday,
    required this.label,
    required this.done,
    required this.missed,
    required this.skipped,
  });

  final int isoWeekday;
  final String label;
  final int done;
  final int missed;
  final int skipped;

  double? get rate {
    final denom = done + missed;
    return denom == 0 ? null : done / denom;
  }
}

class AppSnapshot {
  const AppSnapshot({
    required this.habits,
    required this.habitLogs,
    required this.promptTemplates,
    required this.journalEntries,
    required this.exportedAt,
  });

  final List<Habit> habits;
  final List<HabitLog> habitLogs;
  final List<PromptTemplate> promptTemplates;
  final List<JournalEntry> journalEntries;
  final String exportedAt;

  Map<String, dynamic> toJson() => {
        'version': 1,
        'exported_at': exportedAt,
        'habits': habits.map((e) => e.toJson()).toList(),
        'habit_logs': habitLogs.map((e) => e.toJson()).toList(),
        'prompt_templates': promptTemplates.map((e) => e.toJson()).toList(),
        'journal_entries': journalEntries.map((e) => e.toJson()).toList(),
      };

  static AppSnapshot fromJson(Map<String, dynamic> json) {
    List<T> parseList<T>(
      String key,
      T Function(Map<String, dynamic>) builder,
    ) {
      final raw = json[key];
      if (raw is! List) return <T>[];
      return raw
          .whereType<Map>()
          .map((m) => builder(Map<String, dynamic>.from(m)))
          .toList();
    }

    return AppSnapshot(
      habits: parseList('habits', Habit.fromJson),
      habitLogs: parseList('habit_logs', HabitLog.fromJson),
      promptTemplates: parseList('prompt_templates', PromptTemplate.fromJson),
      journalEntries: parseList('journal_entries', JournalEntry.fromJson),
      exportedAt: (json['exported_at'] as String?) ??
          DateTime.now().toUtc().toIso8601String(),
    );
  }
}

String? _nullableNonEmpty(String? v) => (v == null || v.isEmpty) ? null : v;
