import '../../domain/dates.dart';
import '../../domain/models/domain_models.dart';
import '../db/app_database.dart';

/// Starter dataset used both for instant zero-spinner first render and
/// initial first-run database seeding.
class SeedBundle {
  const SeedBundle({
    required this.habits,
    required this.logs,
    required this.templates,
    required this.journals,
  });

  final List<Habit> habits;
  final List<HabitLog> logs;
  final List<PromptTemplate> templates;
  final List<JournalEntry> journals;
}

/// Seeds clean, neutral sample data on first run so users immediately see
/// the Habit × Day grid, habit detail heatmap/chart, and guided journal templates.
///
/// The 5 starter habit IDs align with the captured demo route structure while
/// using neutral original habit copy (no proprietary branding or assets).
class SeedData {
  SeedData._();

  static const _seededFlag = 'initial_seed_v1';

  static SeedBundle buildDefaultBundle({DateTime? todayRef}) {
    final today = LocalDate.dateOnly(todayRef ?? LocalDate.today());
    final startKey = LocalDate.format(LocalDate.addDays(today, -90));
    final nowIso = LocalDate.nowUtcIso();

    final habits = [
      Habit(
        id: '139746000000001',
        owner: 'local',
        name: 'Morning Walk',
        description: '20 minutes outside before checking email',
        colorHex: '#1976D2',
        iconName: 'directions_walk',
        scheduleType: ScheduleType.daily,
        startDate: startKey,
        sortOrder: 0,
        clientUpdatedAt: nowIso,
        isDirty: true,
      ),
      Habit(
        id: '0e9886000000002',
        owner: 'local',
        name: 'Running',
        description: 'Easy Zone 2 pace',
        colorHex: '#1976D2',
        iconName: 'directions_run',
        scheduleType: ScheduleType.timesPerWeek,
        targetPerWeek: 3,
        startDate: startKey,
        sortOrder: 1,
        clientUpdatedAt: nowIso,
        isDirty: true,
      ),
      Habit(
        id: '07144e000000003',
        owner: 'local',
        name: 'Table Tennis',
        description: 'Footwork and rally practice',
        colorHex: '#1976D2',
        iconName: 'sports_tennis',
        scheduleType: ScheduleType.specificDays,
        scheduleDays: const [2, 4, 6],
        startDate: startKey,
        sortOrder: 2,
        clientUpdatedAt: nowIso,
        isDirty: true,
      ),
      Habit(
        id: 'ce79a6000000004',
        owner: 'local',
        name: 'Tidy Desk',
        description: '5-minute evening reset',
        colorHex: '#1976D2',
        iconName: 'cleaning_services',
        scheduleType: ScheduleType.weekdays,
        startDate: startKey,
        sortOrder: 3,
        clientUpdatedAt: nowIso,
        isDirty: true,
      ),
      Habit(
        id: 'd0824d000000005',
        owner: 'local',
        name: 'Call Family',
        description: 'Check in with parents or siblings',
        colorHex: '#1976D2',
        iconName: 'call',
        scheduleType: ScheduleType.daily,
        startDate: startKey,
        sortOrder: 4,
        clientUpdatedAt: nowIso,
        isDirty: true,
      ),
    ];

    final logs = <HabitLog>[
      HabitLog(
        id: 'seedlog00000001',
        owner: 'local',
        habitId: '07144e000000003',
        logDate: LocalDate.format(LocalDate.addDays(today, -3)),
        status: LogStatus.done,
        note: 'Focused on backhand consistency',
        clientUpdatedAt: nowIso,
        isDirty: true,
      ),
      HabitLog(
        id: 'seedlog00000002',
        owner: 'local',
        habitId: 'd0824d000000005',
        logDate: LocalDate.format(LocalDate.addDays(today, -3)),
        status: LogStatus.done,
        clientUpdatedAt: nowIso,
        isDirty: true,
      ),
      HabitLog(
        id: 'seedlog00000003',
        owner: 'local',
        habitId: 'd0824d000000005',
        logDate: LocalDate.format(LocalDate.addDays(today, -2)),
        status: LogStatus.done,
        note: 'Quick catch-up call',
        clientUpdatedAt: nowIso,
        isDirty: true,
      ),
      HabitLog(
        id: 'seedlog00000004',
        owner: 'local',
        habitId: '0e9886000000002',
        logDate: LocalDate.format(LocalDate.addDays(today, -5)),
        status: LogStatus.done,
        note: '5 km loop',
        clientUpdatedAt: nowIso,
        isDirty: true,
      ),
      HabitLog(
        id: 'seedlog00000005',
        owner: 'local',
        habitId: '139746000000001',
        logDate: LocalDate.format(LocalDate.addDays(today, -6)),
        status: LogStatus.done,
        clientUpdatedAt: nowIso,
        isDirty: true,
      ),
      HabitLog(
        id: 'seedlog00000006',
        owner: 'local',
        habitId: 'ce79a6000000004',
        logDate: LocalDate.format(LocalDate.addDays(today, -4)),
        status: LogStatus.skip,
        note: 'Travel day',
        clientUpdatedAt: nowIso,
        isDirty: true,
      ),
    ];

    final templates = [
      PromptTemplate(
        id: 'tplmorning00001',
        owner: 'local',
        title: 'Morning Intention',
        category: TemplateCategory.morning,
        prompts: const [
          PromptField(
            id: 'p_priority',
            label: 'Top 1 Priority',
            placeholder: 'What single outcome makes today a win?',
          ),
          PromptField(
            id: 'p_grateful',
            label: 'Grateful For',
            placeholder: 'One small thing you appreciate today...',
          ),
        ],
        isDefaultDaily: true,
        sortOrder: 0,
        clientUpdatedAt: nowIso,
        isDirty: true,
      ),
      PromptTemplate(
        id: 'tplevening00002',
        owner: 'local',
        title: 'Evening Review',
        category: TemplateCategory.evening,
        prompts: const [
          PromptField(
            id: 'p_wins',
            label: '3 Wins',
            placeholder: 'Big or small moments that went well...',
          ),
          PromptField(
            id: 'p_learned',
            label: 'Lesson / Note',
            placeholder: 'What would you adjust tomorrow?',
          ),
        ],
        isDefaultDaily: false,
        sortOrder: 1,
        clientUpdatedAt: nowIso,
        isDirty: true,
      ),
      PromptTemplate(
        id: 'tplweekly000003',
        owner: 'local',
        title: 'Weekly Reset',
        category: TemplateCategory.weekly,
        prompts: const [
          PromptField(
            id: 'p_wk_high',
            label: 'Highlight of the Week',
            placeholder: 'Moment or milestone to remember...',
          ),
          PromptField(
            id: 'p_wk_next',
            label: 'Focus for Next Week',
            placeholder: 'One habit or project to protect...',
          ),
        ],
        isDefaultDaily: false,
        sortOrder: 2,
        clientUpdatedAt: nowIso,
        isDirty: true,
      ),
    ];

    final journals = [
      JournalEntry(
        id: 'seedjrn00000001',
        owner: 'local',
        entryDate: LocalDate.format(today),
        templateId: 'tplmorning00001',
        promptAnswers: const {
          'p_priority': PromptAnswer(
            label: 'Top 1 Priority',
            answer: 'Stay consistent with evening reset.',
          ),
          'p_grateful': PromptAnswer(
            label: 'Grateful For',
            answer: 'Quiet morning coffee before starting the day.',
          ),
        },
        bodyMarkdown:
            '## Daily Notes\n\nKeeping things simple and calm.\n\n- Check off today\'s habits\n- Jot a quick evening reflection',
        tags: const ['routine', 'focus'],
        clientUpdatedAt: nowIso,
        isDirty: true,
      ),
      JournalEntry(
        id: 'seedjrn00000002',
        owner: 'local',
        entryDate: LocalDate.format(LocalDate.addDays(today, -1)),
        templateId: 'tplevening00002',
        promptAnswers: const {
          'p_wins': PromptAnswer(
            label: '3 Wins',
            answer: 'Called family, stayed offline after 9pm, cleared inbox.',
          ),
        },
        bodyMarkdown: 'Good steady day. Looking forward to a short run soon.',
        tags: const ['calm'],
        clientUpdatedAt: nowIso,
        isDirty: true,
      ),
    ];

    return SeedBundle(
      habits: habits,
      logs: logs,
      templates: templates,
      journals: journals,
    );
  }

  static Future<void> ensureSeeded(AppDatabase db) async {
    final already = await db.getMeta(_seededFlag);
    if (already == 'true') return;

    final existingHabits = await db.getAllHabits(includeDeleted: true);
    if (existingHabits.isNotEmpty) {
      await db.setMeta(_seededFlag, 'true');
      return;
    }

    final bundle = buildDefaultBundle();
    await db.commitImportTransaction(
      newHabits: bundle.habits,
      logs: bundle.logs,
      journals: bundle.journals,
      templates: bundle.templates,
    );
    await db.setMeta(_seededFlag, 'true');
  }
}
