import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/state/app_controller.dart';
import '../../domain/dates.dart';
import '../../domain/ids.dart';
import '../../domain/models/domain_models.dart';
import '../shared/menu_button.dart';

enum _EditorMode { write, preview, split }

/// Daily Journal screen combining:
/// - User-editable prompt templates (create, edit, reorder, archive)
/// - Label snapshots saved inside `prompt_answers_json`
/// - Freeform Markdown body with Write / Preview / Split toggle (`flutter_markdown_plus`)
/// - Calendar date picker, "On This Day" lookback, and full-text search
/// - Text + Markdown only (no photo attachments in v1)
class JournalScreen extends ConsumerStatefulWidget {
  const JournalScreen({
    super.key,
    this.initialDateKey,
    this.compact = false,
  });

  final String? initialDateKey;
  final bool compact;

  @override
  ConsumerState<JournalScreen> createState() => _JournalScreenState();
}

class _JournalScreenState extends ConsumerState<JournalScreen> {
  late String _dateKey;
  late TextEditingController _bodyCtrl;
  late TextEditingController _tagCtrl;
  late TextEditingController _searchCtrl;
  final Map<String, TextEditingController> _promptCtrls = {};
  final Map<String, String> _promptLabels = {};
  String? _selectedTemplateId;
  List<String> _tags = [];
  _EditorMode _editorMode = _EditorMode.write;
  bool _showSearch = false;
  Timer? _saveDebounce;
  String? _loadedSignature;

  @override
  void initState() {
    super.initState();
    _dateKey = widget.initialDateKey ?? LocalDate.todayKey();
    _bodyCtrl = TextEditingController();
    _tagCtrl = TextEditingController();
    _searchCtrl = TextEditingController();
  }

  @override
  void didUpdateWidget(covariant JournalScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialDateKey != null &&
        widget.initialDateKey != oldWidget.initialDateKey) {
      _dateKey = widget.initialDateKey!;
      _loadedSignature = null;
    }
  }

  @override
  void dispose() {
    _saveDebounce?.cancel();
    _bodyCtrl.dispose();
    _tagCtrl.dispose();
    _searchCtrl.dispose();
    for (final c in _promptCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _syncControllersForDate(AppState state) {
    final entry = state.journalForDate(_dateKey);
    final activeTemplates = state.activeTemplates;
    final defaultTemplate =
        activeTemplates.where((t) => t.isDefaultDaily).firstOrNull ??
            activeTemplates.firstOrNull;
    final desiredTemplateId = entry?.templateId ?? defaultTemplate?.id;
    final sig = '$_dateKey|${entry?.id ?? 'new'}|$desiredTemplateId|${activeTemplates.length}';
    if (_loadedSignature == sig) return;
    _loadedSignature = sig;

    _selectedTemplateId = desiredTemplateId;
    _bodyCtrl.text = entry?.bodyMarkdown ?? '';
    _tags = List<String>.from(entry?.tags ?? const []);

    for (final c in _promptCtrls.values) {
      c.dispose();
    }
    _promptCtrls.clear();
    _promptLabels.clear();

    final tpl = activeTemplates
        .where((t) => t.id == _selectedTemplateId)
        .firstOrNull;
    if (tpl != null) {
      for (final p in tpl.prompts) {
        final existing = entry?.promptAnswers[p.id];
        _promptLabels[p.id] = p.label;
        _promptCtrls[p.id] = TextEditingController(text: existing?.answer ?? '');
      }
    }
    // Preserve any historical prompt answers whose IDs are no longer in the template.
    if (entry != null) {
      entry.promptAnswers.forEach((id, ans) {
        if (!_promptCtrls.containsKey(id)) {
          _promptLabels[id] = ans.label;
          _promptCtrls[id] = TextEditingController(text: ans.answer);
        }
      });
    }
  }

  void _scheduleSave() {
    _saveDebounce?.cancel();
    _saveDebounce = Timer(const Duration(milliseconds: 500), _saveNow);
  }

  Future<void> _saveNow() async {
    final answers = <String, PromptAnswer>{};
    _promptCtrls.forEach((id, ctrl) {
      answers[id] = PromptAnswer(
        label: _promptLabels[id] ?? id,
        answer: ctrl.text,
      );
    });
    await ref.read(appControllerProvider.notifier).saveJournalEntry(
          dateKey: _dateKey,
          templateId: _selectedTemplateId,
          promptAnswers: answers,
          bodyMarkdown: _bodyCtrl.text,
          tags: _tags,
        );
  }

  void _changeDate(String newDateKey) {
    _saveNow();
    setState(() {
      _dateKey = newDateKey;
      _loadedSignature = null;
    });
    if (!widget.compact) {
      context.go('/journal/$newDateKey');
    }
  }

  void _stepDay(int delta) {
    final current = LocalDate.tryParse(_dateKey) ?? LocalDate.today();
    _changeDate(LocalDate.format(LocalDate.addDays(current, delta)));
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(appControllerProvider);
    final theme = Theme.of(context);
    _syncControllersForDate(state);

    final currentDate = LocalDate.tryParse(_dateKey) ?? LocalDate.today();
    final activeTemplates = state.activeTemplates;
    final currentTpl = activeTemplates
        .where((t) => t.id == _selectedTemplateId)
        .firstOrNull;

    // "On This Day" lookback from previous years
    final mmDd = _dateKey.length >= 10 ? _dateKey.substring(5, 10) : '';
    final onThisDay = state.journalEntries
        .where((j) =>
            !j.isDeleted &&
            j.entryDate != _dateKey &&
            j.entryDate.endsWith(mmDd) &&
            !j.isEmpty)
        .toList();

    final searchQuery = _searchCtrl.text.trim().toLowerCase();
    final searchResults = searchQuery.isEmpty
        ? <JournalEntry>[]
        : state.journalEntries.where((j) {
            if (j.isDeleted) return false;
            if (j.bodyMarkdown.toLowerCase().contains(searchQuery)) return true;
            if (j.entryDate.contains(searchQuery)) return true;
            if (j.tags.any((t) => t.toLowerCase().contains(searchQuery))) {
              return true;
            }
            return j.promptAnswers.values.any(
              (a) =>
                  a.label.toLowerCase().contains(searchQuery) ||
                  a.answer.toLowerCase().contains(searchQuery),
            );
          }).toList();

    final padding = widget.compact
        ? const EdgeInsets.all(14)
        : const EdgeInsets.all(16);

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: padding,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 780),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Header
                  Row(
                    children: [
                      Text(
                        widget.compact ? 'Today’s Journal' : 'Journal',
                        style: widget.compact
                            ? theme.textTheme.titleMedium?.copyWith(fontSize: 18)
                            : theme.textTheme.headlineSmall,
                      ),
                      const Spacer(),
                      IconButton(
                        tooltip: 'Search entries',
                        icon: Icon(
                          _showSearch ? Icons.close : Icons.search,
                          size: 20,
                        ),
                        onPressed: () =>
                            setState(() => _showSearch = !_showSearch),
                      ),
                      IconButton(
                        tooltip: 'Manage prompt templates',
                        icon: const Icon(Icons.view_agenda_outlined, size: 20),
                        onPressed: () => _openTemplateManager(context),
                      ),
                      if (!widget.compact) const HeaderMenuButton(),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Date selector bar
                  BeaverCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: 'Previous day',
                          icon: const Icon(Icons.chevron_left, size: 20),
                          onPressed: () => _stepDay(-1),
                        ),
                        Expanded(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(4),
                            onTap: () async {
                              final picked = await showDatePicker(
                                context: context,
                                initialDate: currentDate,
                                firstDate: DateTime(2015),
                                lastDate: DateTime(2035),
                              );
                              if (picked != null) {
                                _changeDate(LocalDate.format(picked));
                              }
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(Icons.calendar_today, size: 15),
                                  const SizedBox(width: 8),
                                  Text(
                                    LocalDate.humanDate(currentDate),
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Next day',
                          icon: const Icon(Icons.chevron_right, size: 20),
                          onPressed: () => _stepDay(1),
                        ),
                        if (_dateKey != LocalDate.todayKey())
                          TextButton(
                            onPressed: () => _changeDate(LocalDate.todayKey()),
                            child: const Text('Today'),
                          ),
                      ],
                    ),
                  ),

                  // Full-text search box
                  if (_showSearch) ...[
                    const SizedBox(height: 10),
                    BeaverCard(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextField(
                            controller: _searchCtrl,
                            autofocus: true,
                            decoration: const InputDecoration(
                              hintText: 'Search journal entries, prompts, or tags...',
                              prefixIcon: Icon(Icons.search, size: 18),
                            ),
                            onChanged: (_) => setState(() {}),
                          ),
                          if (searchQuery.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            if (searchResults.isEmpty)
                              Text(
                                'No matching entries.',
                                style: theme.textTheme.bodySmall,
                              )
                            else
                              for (final res in searchResults.take(8))
                                ListTile(
                                  dense: true,
                                  title: Text(res.entryDate),
                                  subtitle: Text(
                                    res.bodyMarkdown.trim().isNotEmpty
                                        ? res.bodyMarkdown.trim().replaceAll('\n', ' ')
                                        : res.promptAnswers.values
                                            .map((a) => a.answer)
                                            .join(' · '),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  onTap: () {
                                    setState(() => _showSearch = false);
                                    _changeDate(res.entryDate);
                                  },
                                ),
                          ],
                        ],
                      ),
                    ),
                  ],

                  // On This Day lookback
                  if (onThisDay.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    BeaverCard(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'On This Day',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.primary,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 4),
                          for (final old in onThisDay.take(2))
                            InkWell(
                              onTap: () => _changeDate(old.entryDate),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 2),
                                child: Text(
                                  '${old.entryDate}: ${old.bodyMarkdown.replaceAll('\n', ' ')}',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 10),

                  // Template selector & structured prompt fields
                  if (activeTemplates.isNotEmpty)
                    BeaverCard(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Text(
                                'Prompt Template',
                                style: theme.textTheme.bodySmall,
                              ),
                              const Spacer(),
                              DropdownButton<String>(
                                value: currentTpl?.id,
                                underline: const SizedBox.shrink(),
                                isDense: true,
                                items: activeTemplates
                                    .map((t) => DropdownMenuItem(
                                          value: t.id,
                                          child: Text(t.title),
                                        ))
                                    .toList(),
                                onChanged: (newId) {
                                  if (newId == null) return;
                                  final newTpl = activeTemplates
                                      .where((t) => t.id == newId)
                                      .firstOrNull;
                                  setState(() {
                                    _selectedTemplateId = newId;
                                    if (newTpl != null) {
                                      for (final p in newTpl.prompts) {
                                        _promptLabels[p.id] = p.label;
                                        _promptCtrls.putIfAbsent(
                                          p.id,
                                          () => TextEditingController(),
                                        );
                                      }
                                    }
                                  });
                                  _scheduleSave();
                                },
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          for (final entry in _promptCtrls.entries) ...[
                            TextField(
                              controller: entry.value,
                              maxLines: 2,
                              minLines: 1,
                              decoration: InputDecoration(
                                labelText: _promptLabels[entry.key] ?? entry.key,
                                hintText: currentTpl?.prompts
                                    .where((p) => p.id == entry.key)
                                    .firstOrNull
                                    ?.placeholder,
                              ),
                              onChanged: (_) => _scheduleSave(),
                            ),
                            const SizedBox(height: 10),
                          ],
                        ],
                      ),
                    ),

                  const SizedBox(height: 10),

                  // Freeform Markdown editor + Write/Preview/Split toggle
                  BeaverCard(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Text(
                              'Markdown Entry',
                              style: theme.textTheme.bodySmall,
                            ),
                            const Spacer(),
                            SegmentedButton<_EditorMode>(
                              style: const ButtonStyle(
                                visualDensity: VisualDensity.compact,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              segments: [
                                const ButtonSegment(
                                  value: _EditorMode.write,
                                  label: Text('Write'),
                                ),
                                const ButtonSegment(
                                  value: _EditorMode.preview,
                                  label: Text('Preview'),
                                ),
                                if (!widget.compact)
                                  const ButtonSegment(
                                    value: _EditorMode.split,
                                    label: Text('Split'),
                                  ),
                              ],
                              selected: {_editorMode},
                              onSelectionChanged: (s) =>
                                  setState(() => _editorMode = s.first),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        if (_editorMode == _EditorMode.write)
                          _markdownEditorField()
                        else if (_editorMode == _EditorMode.preview)
                          _markdownPreviewPane(theme)
                        else
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: _markdownEditorField()),
                              const SizedBox(width: 12),
                              Expanded(child: _markdownPreviewPane(theme)),
                            ],
                          ),
                        const SizedBox(height: 12),
                        // Tags
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            for (final tag in _tags)
                              Chip(
                                label: Text('#$tag', style: const TextStyle(fontSize: 12)),
                                visualDensity: VisualDensity.compact,
                                onDeleted: () {
                                  setState(() => _tags.remove(tag));
                                  _scheduleSave();
                                },
                              ),
                            SizedBox(
                              width: 140,
                              child: TextField(
                                controller: _tagCtrl,
                                decoration: const InputDecoration(
                                  hintText: 'Add tag + Enter',
                                  isDense: true,
                                  contentPadding: EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 6,
                                  ),
                                ),
                                onSubmitted: (val) {
                                  final clean = val.trim().replaceAll('#', '');
                                  if (clean.isNotEmpty && !_tags.contains(clean)) {
                                    setState(() => _tags.add(clean));
                                    _tagCtrl.clear();
                                    _scheduleSave();
                                  }
                                },
                              ),
                            ),
                          ],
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

  Widget _markdownEditorField() {
    return TextField(
      controller: _bodyCtrl,
      minLines: widget.compact ? 8 : 11,
      maxLines: null,
      keyboardType: TextInputType.multiline,
      decoration: const InputDecoration(
        hintText: 'Write your reflection in Markdown...\n\n# Heading\n- bullet point\n**bold** or _italic_',
        alignLabelWithHint: true,
      ),
      onChanged: (_) => _scheduleSave(),
    );
  }

  Widget _markdownPreviewPane(ThemeData theme) {
    final text = _bodyCtrl.text.trim();
    return Container(
      constraints: const BoxConstraints(minHeight: 200),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppTokens.cardRadius),
        border: Border.all(color: theme.dividerColor),
      ),
      child: text.isEmpty
          ? Text(
              'Nothing written yet.',
              style: theme.textTheme.bodySmall,
            )
          : MarkdownBody(
              data: text,
              selectable: true,
            ),
    );
  }

  Future<void> _openTemplateManager(BuildContext context) async {
    await showDialog<void>(
      context: context,
      builder: (_) => const _TemplateManagerDialog(),
    );
    setState(() => _loadedSignature = null);
  }
}

class _TemplateManagerDialog extends ConsumerWidget {
  const _TemplateManagerDialog();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appControllerProvider);
    final controller = ref.read(appControllerProvider.notifier);
    final templates = state.activeTemplates;

    return AlertDialog(
      title: const Text('Prompt Templates'),
      content: SizedBox(
        width: 440,
        height: 360,
        child: Column(
          children: [
            Expanded(
              child: ReorderableListView.builder(
                itemCount: templates.length,
                onReorderItem: controller.reorderTemplates,
                itemBuilder: (context, idx) {
                  final tpl = templates[idx];
                  return ListTile(
                    key: ValueKey(tpl.id),
                    leading: const Icon(Icons.drag_handle, size: 18),
                    title: Text(tpl.title),
                    subtitle: Text(
                      '${tpl.category.label} · ${tpl.prompts.length} prompts'
                      '${tpl.isDefaultDaily ? ' · Default' : ''}',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Edit',
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          onPressed: () async {
                            final edited = await showDialog<PromptTemplate>(
                              context: context,
                              builder: (_) => _TemplateEditorDialog(existing: tpl),
                            );
                            if (edited != null) {
                              await controller.saveTemplate(edited);
                            }
                          },
                        ),
                        IconButton(
                          tooltip: 'Archive',
                          icon: const Icon(Icons.archive_outlined, size: 18),
                          onPressed: () =>
                              controller.archiveTemplate(tpl.id, archive: true),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton.icon(
          icon: const Icon(Icons.add, size: 18),
          label: const Text('New Template'),
          onPressed: () async {
            final created = await showDialog<PromptTemplate>(
              context: context,
              builder: (_) => const _TemplateEditorDialog(),
            );
            if (created != null) {
              await controller.saveTemplate(created);
            }
          },
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Done'),
        ),
      ],
    );
  }
}

class _TemplateEditorDialog extends StatefulWidget {
  const _TemplateEditorDialog({this.existing});

  final PromptTemplate? existing;

  @override
  State<_TemplateEditorDialog> createState() => _TemplateEditorDialogState();
}

class _TemplateEditorDialogState extends State<_TemplateEditorDialog> {
  late final TextEditingController _titleCtrl;
  late TemplateCategory _category;
  late bool _isDefault;
  late List<TextEditingController> _labelCtrls;
  late List<String> _promptIds;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _titleCtrl = TextEditingController(text: e?.title ?? '');
    _category = e?.category ?? TemplateCategory.custom;
    _isDefault = e?.isDefaultDaily ?? false;
    final prompts = e?.prompts ??
        const [PromptField(id: 'p1', label: 'Reflection', placeholder: '')];
    _promptIds = prompts.map((p) => p.id).toList();
    _labelCtrls =
        prompts.map((p) => TextEditingController(text: p.label)).toList();
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    for (final c in _labelCtrls) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.existing == null ? 'New Template' : 'Edit Template'),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _titleCtrl,
                decoration: const InputDecoration(labelText: 'Template title'),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<TemplateCategory>(
                initialValue: _category,
                items: TemplateCategory.values
                    .map((c) => DropdownMenuItem(value: c, child: Text(c.label)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _category = v);
                },
                decoration: const InputDecoration(labelText: 'Category'),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Default for new dates'),
                value: _isDefault,
                onChanged: (v) => setState(() => _isDefault = v),
              ),
              const Divider(),
              for (var i = 0; i < _labelCtrls.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _labelCtrls[i],
                          decoration: InputDecoration(
                            labelText: 'Prompt ${i + 1}',
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: _labelCtrls.length > 1
                            ? () {
                                setState(() {
                                  _labelCtrls.removeAt(i).dispose();
                                  _promptIds.removeAt(i);
                                });
                              }
                            : null,
                      ),
                    ],
                  ),
                ),
              TextButton.icon(
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Add prompt field'),
                onPressed: () {
                  setState(() {
                    _promptIds.add('p_${IdGenerator.newId().substring(0, 6)}');
                    _labelCtrls.add(TextEditingController());
                  });
                },
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final title = _titleCtrl.text.trim();
            if (title.isEmpty) return;
            final prompts = <PromptField>[];
            for (var i = 0; i < _labelCtrls.length; i++) {
              final label = _labelCtrls[i].text.trim();
              if (label.isNotEmpty) {
                prompts.add(PromptField(id: _promptIds[i], label: label));
              }
            }
            final tpl = (widget.existing ??
                    PromptTemplate(
                      id: IdGenerator.newId(),
                      owner: 'local',
                      title: title,
                      clientUpdatedAt: LocalDate.nowUtcIso(),
                    ))
                .copyWith(
              title: title,
              category: _category,
              prompts: prompts,
              isDefaultDaily: _isDefault,
            );
            Navigator.of(context).pop(tpl);
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}
