/// <reference path="../pb_data/types.d.ts" />

// PocketBase v0.23+ schema migration for Habit & Journal App.
// Creates habits, prompt_templates, habit_logs, and journal_entries collections
// with unique indexes and strict per-user API access rules.
migrate((app) => {
  const users = app.findCollectionByNameOrId("users");
  const ownerRule = '@request.auth.id != "" && owner = @request.auth.id';
  const createRule = '@request.auth.id != "" && @request.body.owner = @request.auth.id';

  const habits = new Collection({
    type: "base",
    name: "habits",
    listRule: ownerRule,
    viewRule: ownerRule,
    createRule: createRule,
    updateRule: ownerRule,
    deleteRule: ownerRule,
    fields: [
      {
        name: "owner",
        type: "relation",
        required: true,
        maxSelect: 1,
        cascadeDelete: true,
        collectionId: users.id,
      },
      { name: "name", type: "text", required: true },
      { name: "description", type: "text" },
      { name: "color_hex", type: "text" },
      { name: "icon_name", type: "text" },
      {
        name: "schedule_type",
        type: "select",
        required: true,
        maxSelect: 1,
        values: ["daily", "weekdays", "specific_days", "times_per_week"],
      },
      { name: "schedule_days", type: "json" },
      { name: "target_per_week", type: "number", onlyInt: true, min: 1, max: 7 },
      { name: "start_date", type: "text", required: true },
      { name: "archived_at", type: "text" },
      { name: "sort_order", type: "number", onlyInt: true },
      { name: "reminder_time", type: "text" },
      { name: "client_updated_at", type: "text", required: true },
      { name: "deleted_at", type: "text" },
      { name: "created", type: "autodate", onCreate: true, onUpdate: false },
      { name: "updated", type: "autodate", onCreate: true, onUpdate: true },
    ],
  });
  app.save(habits);

  const promptTemplates = new Collection({
    type: "base",
    name: "prompt_templates",
    listRule: ownerRule,
    viewRule: ownerRule,
    createRule: createRule,
    updateRule: ownerRule,
    deleteRule: ownerRule,
    fields: [
      {
        name: "owner",
        type: "relation",
        required: true,
        maxSelect: 1,
        cascadeDelete: true,
        collectionId: users.id,
      },
      { name: "title", type: "text", required: true },
      {
        name: "category",
        type: "select",
        required: true,
        maxSelect: 1,
        values: ["morning", "evening", "weekly", "custom"],
      },
      { name: "prompts_json", type: "json" },
      { name: "is_default_daily", type: "bool" },
      { name: "sort_order", type: "number", onlyInt: true },
      { name: "archived_at", type: "text" },
      { name: "client_updated_at", type: "text", required: true },
      { name: "deleted_at", type: "text" },
      { name: "created", type: "autodate", onCreate: true, onUpdate: false },
      { name: "updated", type: "autodate", onCreate: true, onUpdate: true },
    ],
  });
  app.save(promptTemplates);

  const habitLogs = new Collection({
    type: "base",
    name: "habit_logs",
    listRule: ownerRule,
    viewRule: ownerRule,
    createRule: createRule,
    updateRule: ownerRule,
    deleteRule: ownerRule,
    fields: [
      {
        name: "owner",
        type: "relation",
        required: true,
        maxSelect: 1,
        cascadeDelete: true,
        collectionId: users.id,
      },
      {
        name: "habit_id",
        type: "relation",
        required: true,
        maxSelect: 1,
        cascadeDelete: true,
        collectionId: habits.id,
      },
      { name: "log_date", type: "text", required: true },
      {
        name: "status",
        type: "select",
        required: true,
        maxSelect: 1,
        values: ["done", "missed", "skip"],
      },
      { name: "note", type: "text" },
      { name: "client_updated_at", type: "text", required: true },
      { name: "deleted_at", type: "text" },
      { name: "created", type: "autodate", onCreate: true, onUpdate: false },
      { name: "updated", type: "autodate", onCreate: true, onUpdate: true },
    ],
  });
  habitLogs.addIndex("idx_habit_logs_unique", true, "owner, habit_id, log_date", "");
  app.save(habitLogs);

  const journalEntries = new Collection({
    type: "base",
    name: "journal_entries",
    listRule: ownerRule,
    viewRule: ownerRule,
    createRule: createRule,
    updateRule: ownerRule,
    deleteRule: ownerRule,
    fields: [
      {
        name: "owner",
        type: "relation",
        required: true,
        maxSelect: 1,
        cascadeDelete: true,
        collectionId: users.id,
      },
      { name: "entry_date", type: "text", required: true },
      {
        name: "template_id",
        type: "relation",
        required: false,
        maxSelect: 1,
        cascadeDelete: false,
        collectionId: promptTemplates.id,
      },
      { name: "prompt_answers_json", type: "json" },
      { name: "body_markdown", type: "text" },
      { name: "tags_json", type: "json" },
      { name: "client_updated_at", type: "text", required: true },
      { name: "deleted_at", type: "text" },
      { name: "created", type: "autodate", onCreate: true, onUpdate: false },
      { name: "updated", type: "autodate", onCreate: true, onUpdate: true },
    ],
  });
  journalEntries.addIndex("idx_journal_entries_unique", true, "owner, entry_date", "");
  app.save(journalEntries);
}, (app) => {
  for (const name of ["journal_entries", "habit_logs", "prompt_templates", "habits"]) {
    try {
      const col = app.findCollectionByNameOrId(name);
      app.delete(col);
    } catch (_) {
      // Already deleted.
    }
  }
});
