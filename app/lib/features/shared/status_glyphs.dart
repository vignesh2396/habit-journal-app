import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../domain/models/domain_models.dart';

/// Crisp status icon matching the captured Beaver grid:
/// - `done`: `#1976D2` checkmark
/// - `skip`: amber soft horizontal dash / rest icon
/// - `missed` / `pending`: `#BDBDBD` `×` close icon
/// - `notDue`: subtle dot
class StatusGlyph extends StatelessWidget {
  const StatusGlyph({
    super.key,
    required this.status,
    this.size = 20,
    this.accentColor,
    this.hasNote = false,
  });

  final EffectiveDayStatus status;
  final double size;
  final Color? accentColor;
  final bool hasNote;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final muted = isDark ? AppTokens.darkIconMuted : AppTokens.lightIconMuted;
    final checkColor = accentColor ??
        (isDark ? AppTokens.chartBlue : AppTokens.primaryBlue);

    Widget icon;
    switch (status) {
      case EffectiveDayStatus.done:
        icon = Icon(Icons.check, size: size, color: checkColor);
      case EffectiveDayStatus.skip:
        icon = Icon(
          Icons.remove_circle_outline,
          size: size - 2,
          color: AppTokens.skipAmber,
        );
      case EffectiveDayStatus.notDue:
        icon = Container(
          width: 5,
          height: 5,
          decoration: BoxDecoration(
            color: muted.withValues(alpha: 0.45),
            shape: BoxShape.circle,
          ),
        );
      case EffectiveDayStatus.missed:
      case EffectiveDayStatus.pending:
        icon = Icon(Icons.close, size: size, color: muted);
    }

    if (!hasNote) return icon;
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        icon,
        Positioned(
          top: -1,
          right: -3,
          child: Container(
            width: 5,
            height: 5,
            decoration: const BoxDecoration(
              color: AppTokens.skipAmber,
              shape: BoxShape.circle,
            ),
          ),
        ),
      ],
    );
  }
}

/// Dialog for creating or editing a habit with schedule, color, and reminder time.
class HabitEditorDialog extends StatefulWidget {
  const HabitEditorDialog({super.key, this.existing});

  final Habit? existing;

  @override
  State<HabitEditorDialog> createState() => _HabitEditorDialogState();
}

class _HabitEditorDialogState extends State<HabitEditorDialog> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _reminderCtrl;
  late ScheduleType _scheduleType;
  late Set<int> _selectedDays;
  late int _targetPerWeek;
  late String _colorHex;

  static const _colors = [
    '#1976D2',
    '#5898D4',
    '#26A69A',
    '#22C55E',
    '#F59E0B',
    '#9C27B0',
    '#C10015',
  ];

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameCtrl = TextEditingController(text: e?.name ?? '');
    _descCtrl = TextEditingController(text: e?.description ?? '');
    _reminderCtrl = TextEditingController(text: e?.reminderTime ?? '');
    _scheduleType = e?.scheduleType ?? ScheduleType.daily;
    _selectedDays = Set<int>.from(e?.scheduleDays ?? [1, 2, 3, 4, 5, 6, 7]);
    _targetPerWeek = e?.targetPerWeek ?? 3;
    _colorHex = e?.colorHex ?? '#1976D2';
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _reminderCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    const dayLabels = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

    return AlertDialog(
      title: Text(isEdit ? 'Edit Habit' : 'Add Habit'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _nameCtrl,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Habit name'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _descCtrl,
                decoration: const InputDecoration(
                  labelText: 'Short cue / description (optional)',
                ),
              ),
              const SizedBox(height: 16),
              Text('Schedule', style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 6),
              DropdownButtonFormField<ScheduleType>(
                initialValue: _scheduleType,
                decoration: const InputDecoration(isDense: true),
                items: ScheduleType.values
                    .map((s) => DropdownMenuItem(value: s, child: Text(s.label)))
                    .toList(),
                onChanged: (val) {
                  if (val != null) setState(() => _scheduleType = val);
                },
              ),
              if (_scheduleType == ScheduleType.specificDays) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: List.generate(7, (idx) {
                    final day = idx + 1;
                    final selected = _selectedDays.contains(day);
                    return FilterChip(
                      label: Text(dayLabels[idx]),
                      selected: selected,
                      onSelected: (on) {
                        setState(() {
                          if (on) {
                            _selectedDays.add(day);
                          } else if (_selectedDays.length > 1) {
                            _selectedDays.remove(day);
                          }
                        });
                      },
                    );
                  }),
                ),
              ],
              if (_scheduleType == ScheduleType.timesPerWeek) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Text('Target per week: $_targetPerWeek×'),
                    Expanded(
                      child: Slider(
                        min: 1,
                        max: 7,
                        divisions: 6,
                        value: _targetPerWeek.toDouble(),
                        onChanged: (v) =>
                            setState(() => _targetPerWeek = v.round()),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 14),
              Text('Accent color', style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: _colors.map((hex) {
                  final c = AppTokens.parseHex(hex);
                  final selected =
                      _colorHex.toUpperCase() == hex.toUpperCase();
                  return GestureDetector(
                    onTap: () => setState(() => _colorHex = hex),
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: c,
                        shape: BoxShape.circle,
                        border: selected
                            ? Border.all(
                                color: Theme.of(context).colorScheme.onSurface,
                                width: 2.5,
                              )
                            : null,
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _reminderCtrl,
                decoration: const InputDecoration(
                  labelText: 'Reminder time HH:mm (optional, Android)',
                  hintText: '07:30',
                ),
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
            final name = _nameCtrl.text.trim();
            if (name.isEmpty) return;
            Navigator.of(context).pop({
              'name': name,
              'description': _descCtrl.text.trim(),
              'scheduleType': _scheduleType,
              'scheduleDays': _selectedDays.toList()..sort(),
              'targetPerWeek': _targetPerWeek,
              'colorHex': _colorHex,
              'reminderTime': _reminderCtrl.text.trim().isEmpty
                  ? null
                  : _reminderCtrl.text.trim(),
            });
          },
          child: Text(isEdit ? 'Save' : 'Create'),
        ),
      ],
    );
  }
}

/// Dialog for editing a cell-level note and status (`done` / `skip` / `missed`).
class LogCellDialog extends StatefulWidget {
  const LogCellDialog({
    super.key,
    required this.habitName,
    required this.dateKey,
    required this.initialStatus,
    required this.initialNote,
  });

  final String habitName;
  final String dateKey;
  final LogStatus initialStatus;
  final String initialNote;

  @override
  State<LogCellDialog> createState() => _LogCellDialogState();
}

class _LogCellDialogState extends State<LogCellDialog> {
  late LogStatus _status;
  late final TextEditingController _noteCtrl;

  @override
  void initState() {
    super.initState();
    _status = widget.initialStatus;
    _noteCtrl = TextEditingController(text: widget.initialNote);
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('${widget.habitName} · ${widget.dateKey}'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SegmentedButton<LogStatus>(
              segments: const [
                ButtonSegment(value: LogStatus.done, label: Text('Done')),
                ButtonSegment(value: LogStatus.skip, label: Text('Skip')),
                ButtonSegment(value: LogStatus.missed, label: Text('Missed')),
              ],
              selected: {_status},
              onSelectionChanged: (s) => setState(() => _status = s.first),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _noteCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Cell note (optional)',
                hintText: 'Add a quick remark for this day...',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop({
            'status': _status,
            'note': _noteCtrl.text.trim(),
          }),
          child: const Text('Save'),
        ),
      ],
    );
  }
}
