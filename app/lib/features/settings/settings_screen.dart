import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/state/app_controller.dart';
import '../../domain/excel_exporter.dart';
import '../../domain/excel_importer.dart';
import '../../platform/app_lock_service.dart';
import '../../platform/app_updater.dart';
import '../../platform/file_saver.dart';
import '../shared/menu_button.dart';

/// Settings & Data screen:
/// - Multi-tab Excel (.xlsx) one-time importer wizard with dry-run preview
/// - Ongoing export to .xlsx, .csv, and full lossless .json backup (+ restore)
/// - Self-hosted PocketBase URL, auth, Sync Now, status & pending outbox count
/// - Daily reminder notification preferences (Android guarded)
/// - Optional Android biometric / PIN app lock
/// - Light / Dark / System theme toggle
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _urlCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _updateRepoCtrl = TextEditingController();
  bool _initializedSyncFields = false;
  bool _initializedUpdateFields = false;
  bool _checkingUpdate = false;
  bool _downloadingUpdate = false;
  double? _downloadProgress;
  String? _updateMessage;
  String? _pendingApkPath;
  String? _statusBanner;

  @override
  void dispose() {
    _urlCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    _updateRepoCtrl.dispose();
    super.dispose();
  }

  void _showSnack(String msg) {
    if (!mounted) return;
    setState(() => _statusBanner = msg);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(appControllerProvider);
    final controller = ref.read(appControllerProvider.notifier);
    final theme = Theme.of(context);

    if (!_initializedSyncFields && state.isReady) {
      _urlCtrl.text = state.sync.serverUrl;
      _emailCtrl.text = state.sync.email ?? '';
      _initializedSyncFields = true;
    }
    if (!_initializedUpdateFields && state.isReady) {
      _updateRepoCtrl.text = state.updateRepo;
      _initializedUpdateFields = true;
    }

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Text('Settings & Data', style: theme.textTheme.headlineSmall),
                      const Spacer(),
                      const HeaderMenuButton(),
                    ],
                  ),
                  if (_statusBanner != null) ...[
                    const SizedBox(height: 10),
                    BeaverCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.info_outline,
                              size: 18, color: theme.colorScheme.primary),
                          const SizedBox(width: 8),
                          Expanded(child: Text(_statusBanner!)),
                          IconButton(
                            icon: const Icon(Icons.close, size: 16),
                            onPressed: () => setState(() => _statusBanner = null),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),

                  // 1. Appearance
                  BeaverCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Appearance', style: theme.textTheme.titleMedium),
                        const SizedBox(height: 10),
                        SegmentedButton<ThemeMode>(
                          segments: const [
                            ButtonSegment(
                              value: ThemeMode.light,
                              label: Text('Light'),
                              icon: Icon(Icons.light_mode_outlined, size: 16),
                            ),
                            ButtonSegment(
                              value: ThemeMode.dark,
                              label: Text('Dark'),
                              icon: Icon(Icons.dark_mode_outlined, size: 16),
                            ),
                            ButtonSegment(
                              value: ThemeMode.system,
                              label: Text('System'),
                              icon: Icon(Icons.brightness_auto_outlined, size: 16),
                            ),
                          ],
                          selected: {state.themeMode},
                          onSelectionChanged: (s) =>
                              controller.setThemeMode(s.first),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // 2. Excel Import & Ongoing Exports
                  BeaverCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Data Import & Export',
                            style: theme.textTheme.titleMedium),
                        const SizedBox(height: 6),
                        Text(
                          'Import multi-tab Excel (.xlsx) history with preview & token mapping, or export your data anytime.',
                          style: theme.textTheme.bodySmall,
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            FilledButton.icon(
                              icon: const Icon(Icons.upload_file, size: 18),
                              label: const Text('Import .xlsx Wizard'),
                              onPressed: () => _startXlsxImport(context),
                            ),
                            OutlinedButton.icon(
                              icon: const Icon(Icons.table_chart_outlined, size: 18),
                              label: const Text('Export .xlsx'),
                              onPressed: () async {
                                final bytes = ExcelExporter.exportXlsx(
                                  habits: state.habits,
                                  logs: state.logs,
                                  templates: state.templates,
                                  journalEntries: state.journalEntries,
                                );
                                await FileSaver.saveBytes(
                                  bytes: bytes,
                                  filename: 'habit_journal_export.xlsx',
                                  mimeType:
                                      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
                                );
                                _showSnack('Exported habit_journal_export.xlsx');
                              },
                            ),
                            OutlinedButton.icon(
                              icon: const Icon(Icons.description_outlined, size: 18),
                              label: const Text('Export CSV'),
                              onPressed: () async {
                                final habitCsv = ExcelExporter.exportHabitLogsCsv(
                                  habits: state.habits,
                                  logs: state.logs,
                                );
                                await FileSaver.saveText(
                                  text: habitCsv,
                                  filename: 'habit_logs.csv',
                                  mimeType: 'text/csv',
                                );
                                _showSnack('Exported habit_logs.csv');
                              },
                            ),
                            OutlinedButton.icon(
                              icon: const Icon(Icons.book_outlined, size: 18),
                              label: const Text('Journal CSV'),
                              onPressed: () async {
                                final jCsv = ExcelExporter.exportJournalCsv(
                                  templates: state.templates,
                                  journalEntries: state.journalEntries,
                                );
                                await FileSaver.saveText(
                                  text: jCsv,
                                  filename: 'journal_entries.csv',
                                  mimeType: 'text/csv',
                                );
                                _showSnack('Exported journal_entries.csv');
                              },
                            ),
                            OutlinedButton.icon(
                              icon: const Icon(Icons.backup_outlined, size: 18),
                              label: const Text('JSON Backup'),
                              onPressed: () async {
                                final jsonText = ExcelExporter.exportJsonSnapshot(
                                  habits: state.habits,
                                  logs: state.logs,
                                  templates: state.templates,
                                  journalEntries: state.journalEntries,
                                );
                                await FileSaver.saveText(
                                  text: jsonText,
                                  filename: 'habit_journal_backup.json',
                                  mimeType: 'application/json',
                                );
                                _showSnack('Exported habit_journal_backup.json');
                              },
                            ),
                            OutlinedButton.icon(
                              icon: const Icon(Icons.restore, size: 18),
                              label: const Text('Restore JSON'),
                              onPressed: () => _restoreJson(context),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // 3. PocketBase Sync
                  BeaverCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text('PocketBase Sync',
                                style: theme.textTheme.titleMedium),
                            const Spacer(),
                            Chip(
                              visualDensity: VisualDensity.compact,
                              label: Text(
                                state.sync.isSignedIn ? 'Connected' : 'Local-only',
                                style: const TextStyle(fontSize: 11.5),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Pending local changes: ${state.sync.pendingDirtyCount}'
                          '${state.sync.lastSyncedAt != null ? ' · Last synced: ${state.sync.lastSyncedAt}' : ''}',
                          style: theme.textTheme.bodySmall,
                        ),
                        if (state.sync.lastError != null) ...[
                          const SizedBox(height: 6),
                          Text(
                            state.sync.lastError!,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppTokens.dangerRed,
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        TextField(
                          controller: _urlCtrl,
                          decoration: const InputDecoration(
                            labelText: 'PocketBase Server URL',
                            hintText: 'https://pb.your-domain.example',
                          ),
                        ),
                        const SizedBox(height: 10),
                        if (!state.sync.isSignedIn) ...[
                          TextField(
                            controller: _emailCtrl,
                            decoration: const InputDecoration(labelText: 'Email'),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _passCtrl,
                            obscureText: true,
                            decoration: const InputDecoration(labelText: 'Password'),
                          ),
                          const SizedBox(height: 12),
                          FilledButton.icon(
                            icon: const Icon(Icons.login, size: 18),
                            label: const Text('Sign In & Sync'),
                            onPressed: () async {
                              final err = await controller.signInPocketBase(
                                serverUrl: _urlCtrl.text,
                                email: _emailCtrl.text,
                                password: _passCtrl.text,
                              );
                              if (err != null) {
                                _showSnack('Sign-in failed: $err');
                              } else {
                                _passCtrl.clear();
                                _showSnack('Signed in and synced with PocketBase.');
                              }
                            },
                          ),
                        ] else ...[
                          Text(
                            'Signed in as ${state.sync.email ?? state.sync.userId}',
                            style: theme.textTheme.bodyMedium,
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            children: [
                              FilledButton.icon(
                                icon: state.sync.isSyncing
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : const Icon(Icons.sync, size: 18),
                                label: const Text('Sync Now'),
                                onPressed: state.sync.isSyncing
                                    ? null
                                    : () async {
                                        final res = await controller.syncNow();
                                        _showSnack(
                                          res.success
                                              ? 'Synced! Pushed ${res.pushed}, pulled ${res.pulled}.'
                                              : 'Sync failed: ${res.errorMessage}',
                                        );
                                      },
                              ),
                              OutlinedButton.icon(
                                icon: const Icon(Icons.logout, size: 18),
                                label: const Text('Sign Out'),
                                onPressed: () async {
                                  await controller.signOutPocketBase();
                                  _showSnack('Signed out.');
                                },
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // 4. Daily Reminders (Android)
                  BeaverCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Daily Reminders',
                            style: theme.textTheme.titleMedium),
                        const SizedBox(height: 4),
                        Text(
                          'Scheduled locally on Android via flutter_local_notifications (ignored on Web).',
                          style: theme.textTheme.bodySmall,
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Evening check-in reminder'),
                          subtitle: Text('Time: ${state.eveningReminderTime}'),
                          value: state.eveningReminderEnabled,
                          onChanged: (on) => controller.setEveningReminder(
                            enabled: on,
                            hhMm: state.eveningReminderTime,
                          ),
                        ),
                        TextButton(
                          onPressed: () async {
                            final parts = state.eveningReminderTime.split(':');
                            final picked = await showTimePicker(
                              context: context,
                              initialTime: TimeOfDay(
                                hour: int.tryParse(parts.first) ?? 20,
                                minute: parts.length > 1
                                    ? (int.tryParse(parts[1]) ?? 30)
                                    : 30,
                              ),
                            );
                            if (picked != null) {
                              final hh = picked.hour.toString().padLeft(2, '0');
                              final mm = picked.minute.toString().padLeft(2, '0');
                              await controller.setEveningReminder(
                                enabled: state.eveningReminderEnabled,
                                hhMm: '$hh:$mm',
                              );
                            }
                          },
                          child: const Text('Change check-in time'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // 5. App Lock (Android)
                  BeaverCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('App Lock (Android)',
                            style: theme.textTheme.titleMedium),
                        const SizedBox(height: 4),
                        Text(
                          AppLockService.isSupported
                              ? 'Protect this app with device biometrics or a fallback PIN.'
                              : 'Available on Android APK builds. Web relies on browser & PocketBase authentication.',
                          style: theme.textTheme.bodySmall,
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Require unlock on start / resume'),
                          value: state.appLockEnabled,
                          onChanged: AppLockService.isSupported
                              ? (on) => controller.setAppLock(enabled: on)
                              : null,
                        ),
                        if (AppLockService.isSupported) ...[
                          const SizedBox(height: 8),
                          DropdownButtonFormField<int>(
                            initialValue: const [0, 1, 5, 15, 30]
                                    .contains(state.appLockTimeoutMinutes)
                                ? state.appLockTimeoutMinutes
                                : 5,
                            decoration: const InputDecoration(
                              labelText: 'Re-lock timeout after background',
                            ),
                            items: const [
                              DropdownMenuItem(value: 0, child: Text('Immediately')),
                              DropdownMenuItem(value: 1, child: Text('After 1 minute')),
                              DropdownMenuItem(value: 5, child: Text('After 5 minutes')),
                              DropdownMenuItem(value: 15, child: Text('After 15 minutes')),
                              DropdownMenuItem(value: 30, child: Text('After 30 minutes')),
                            ],
                            onChanged: (minutes) {
                              if (minutes != null) {
                                controller.setAppLock(
                                  enabled: state.appLockEnabled,
                                  timeoutMinutes: minutes,
                                );
                              }
                            },
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              OutlinedButton.icon(
                                icon: const Icon(Icons.pin_outlined, size: 18),
                                label: Text(
                                  state.hasAppLockPin
                                      ? 'Change Fallback PIN'
                                      : 'Set Fallback PIN',
                                ),
                                onPressed: () => _showPinSetupDialog(context),
                              ),
                              if (state.hasAppLockPin)
                                TextButton(
                                  onPressed: () async {
                                    await controller.clearAppLockPin();
                                    _showSnack('Fallback PIN removed.');
                                  },
                                  child: const Text('Remove PIN'),
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // 6. App Updates (GitHub Releases, Android)
                  BeaverCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text('App Updates (Android)',
                                style: theme.textTheme.titleMedium),
                            const Spacer(),
                            Text(
                              state.appVersion.displayVersion,
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          AppUpdater.isSupported
                              ? 'Check a public GitHub repo for newer signed APK releases. Android still prompts before installing.'
                              : 'Available on Android APK builds. Web updates load when you redeploy and refresh.',
                          style: theme.textTheme.bodySmall,
                        ),
                        if (AppUpdater.isSupported) ...[
                          const SizedBox(height: 10),
                          TextField(
                            controller: _updateRepoCtrl,
                            autocorrect: false,
                            enableSuggestions: false,
                            decoration: const InputDecoration(
                              labelText: 'GitHub repository (owner/repo)',
                              hintText: 'username/habit-journal-app',
                            ),
                          ),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Check automatically on launch'),
                            value: state.autoCheckUpdates,
                            onChanged: (on) => controller.setUpdateSettings(
                              repo: _updateRepoCtrl.text,
                              autoCheck: on,
                            ),
                          ),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              OutlinedButton.icon(
                                icon: const Icon(Icons.save_outlined, size: 18),
                                label: const Text('Save Repo'),
                                onPressed: () async {
                                  final slug = _updateRepoCtrl.text.trim();
                                  if (slug.isNotEmpty &&
                                      !AppUpdater.isValidRepoSlug(slug)) {
                                    _showSnack(
                                      'Enter repository as owner/repo.',
                                    );
                                    return;
                                  }
                                  await controller.setUpdateSettings(
                                    repo: slug,
                                    autoCheck: state.autoCheckUpdates,
                                  );
                                  setState(() => _pendingApkPath = null);
                                  _showSnack('Update repository saved.');
                                },
                              ),
                              FilledButton.icon(
                                icon: _checkingUpdate
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Icon(Icons.refresh, size: 18),
                                label: const Text('Check for Updates'),
                                onPressed: _checkingUpdate || _downloadingUpdate
                                    ? null
                                    : () => _handleCheckUpdates(controller),
                              ),
                            ],
                          ),
                          if (_updateMessage != null) ...[
                            const SizedBox(height: 8),
                            Text(
                              _updateMessage!,
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                          if (state.availableUpdate != null) ...[
                            const Divider(height: 20),
                            _buildAvailableUpdateSection(
                              theme,
                              state.availableUpdate!,
                            ),
                          ],
                        ],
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

  Widget _buildAvailableUpdateSection(ThemeData theme, ReleaseInfo release) {
    final sizeMb = release.sizeBytes > 0
        ? '${(release.sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB'
        : 'Unknown size';
    final hasChecksum =
        release.sha256Hex != null || release.sha256AssetUrl != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'New version available: ${release.tagName}',
          style: theme.textTheme.titleSmall?.copyWith(
            color: theme.colorScheme.primary,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          '${release.assetName} · $sizeMb'
          '${hasChecksum ? ' · SHA-256 check' : ''}',
          style: theme.textTheme.bodySmall,
        ),
        if (release.notes.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            release.notes,
            maxLines: 5,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall,
          ),
        ],
        if (_downloadingUpdate) ...[
          const SizedBox(height: 10),
          LinearProgressIndicator(value: _downloadProgress),
          const SizedBox(height: 4),
          Text(
            _downloadProgress == null
                ? 'Downloading APK...'
                : 'Downloading... ${(_downloadProgress! * 100).round()}%',
            style: theme.textTheme.bodySmall,
          ),
        ],
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              icon: const Icon(Icons.system_update_outlined, size: 18),
              label: Text(
                _pendingApkPath != null ? 'Install Now' : 'Download & Install',
              ),
              onPressed: _downloadingUpdate
                  ? null
                  : () => _handleDownloadAndInstall(release),
            ),
            TextButton(
              onPressed: _downloadingUpdate
                  ? null
                  : () {
                      setState(() {
                        _pendingApkPath = null;
                        _updateMessage = null;
                      });
                      ref
                          .read(appControllerProvider.notifier)
                          .dismissAvailableUpdate();
                    },
              child: const Text('Dismiss'),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _handleCheckUpdates(AppController controller) async {
    final slug = _updateRepoCtrl.text.trim();
    if (!AppUpdater.isValidRepoSlug(slug)) {
      _showSnack('Enter repository as owner/repo first.');
      return;
    }
    setState(() {
      _checkingUpdate = true;
      _updateMessage = null;
      _pendingApkPath = null;
    });
    try {
      final result = await controller.checkForAppUpdates(repoOverride: slug);
      if (!mounted || result == null) return;
      final msg = result.isUpdateAvailable
          ? 'Found ${result.latest.tagName} (current: ${result.current.displayVersion}).'
          : 'You are up to date (${result.current.displayVersion}).';
      setState(() => _updateMessage = msg);
    } catch (e) {
      if (!mounted) return;
      setState(() => _updateMessage = 'Update check failed: $e');
    } finally {
      if (mounted) setState(() => _checkingUpdate = false);
    }
  }

  Future<void> _handleDownloadAndInstall(ReleaseInfo release) async {
    final canInstall = await AppUpdater.canInstallPackages();
    if (!canInstall) {
      await AppUpdater.openInstallPermissionSettings();
      if (!mounted) return;
      setState(() => _updateMessage =
          'Allow "Install unknown apps" for Habit & Journal, then tap Download & Install again.');
      return;
    }

    setState(() {
      _downloadingUpdate = true;
      _downloadProgress = 0;
      _updateMessage = null;
    });
    try {
      final apkPath = _pendingApkPath ??
          await AppUpdater.downloadAndVerifyApk(
            release,
            onProgress: (received, total) {
              if (!mounted) return;
              setState(() {
                _downloadProgress = total > 0 ? received / total : null;
              });
            },
          );
      if (!mounted) return;
      setState(() {
        _pendingApkPath = apkPath;
        _updateMessage = 'Opening Android installer for ${release.tagName}...';
      });
      await AppUpdater.launchInstaller(apkPath);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _pendingApkPath = null;
        _updateMessage = 'Update failed: $e';
      });
    } finally {
      if (mounted) setState(() => _downloadingUpdate = false);
    }
  }

  Future<void> _showPinSetupDialog(BuildContext context) async {
    final pinCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    String? error;
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Fallback PIN'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: pinCtrl,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 8,
                decoration: const InputDecoration(
                  labelText: 'PIN (4–8 digits)',
                  counterText: '',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: confirmCtrl,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 8,
                decoration: const InputDecoration(
                  labelText: 'Confirm PIN',
                  counterText: '',
                ),
              ),
              if (error != null) ...[
                const SizedBox(height: 8),
                Text(
                  error!,
                  style: TextStyle(
                    color: Theme.of(ctx).colorScheme.error,
                    fontSize: 12,
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                final pin = pinCtrl.text.trim();
                final confirm = confirmCtrl.text.trim();
                if (!RegExp(r'^\d{4,8}$').hasMatch(pin)) {
                  setLocal(() => error = 'Enter 4 to 8 digits.');
                  return;
                }
                if (pin != confirm) {
                  setLocal(() => error = 'PIN entries do not match.');
                  return;
                }
                await ref
                    .read(appControllerProvider.notifier)
                    .setAppLockPin(pin);
                if (ctx.mounted) Navigator.of(ctx).pop(true);
              },
              child: const Text('Save PIN'),
            ),
          ],
        ),
      ),
    );
    pinCtrl.dispose();
    confirmCtrl.dispose();
    if (saved == true) {
      _showSnack('Fallback PIN saved.');
    }
  }

  Future<void> _restoreJson(BuildContext context) async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    if (files.isEmpty) return;
    final bytes = await files.first.readAsBytes();
    if (bytes.isEmpty) return;
    try {
      await ref
          .read(appControllerProvider.notifier)
          .restoreJsonSnapshot(utf8.decode(bytes));
      _showSnack('JSON backup restored cleanly.');
    } catch (e) {
      _showSnack('Failed to restore JSON: $e');
    }
  }

  Future<void> _startXlsxImport(BuildContext context) async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['xlsx'],
    );
    if (files.isEmpty) return;
    final bytes = await files.first.readAsBytes();
    if (bytes.isEmpty || !context.mounted) return;

    final committed = await showDialog<int>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _XlsxImportWizardDialog(bytes: bytes),
    );
    if (committed != null) {
      _showSnack('Imported $committed habit log / journal records.');
    }
  }
}

class _XlsxImportWizardDialog extends ConsumerStatefulWidget {
  const _XlsxImportWizardDialog({required this.bytes});

  final Uint8List bytes;

  @override
  ConsumerState<_XlsxImportWizardDialog> createState() =>
      _XlsxImportWizardDialogState();
}

class _XlsxImportWizardDialogState
    extends ConsumerState<_XlsxImportWizardDialog> {
  late final List<SheetInspection> _inspections;
  late List<SheetImportConfig> _configs;
  ImportTokenMap _tokenMap = const ImportTokenMap();
  late final TextEditingController _doneCtrl;
  late final TextEditingController _missedCtrl;
  late final TextEditingController _skipCtrl;
  int _step = 0; // 0 = sheets & tokens, 1 = dry-run preview
  ImportPlan? _plan;

  @override
  void initState() {
    super.initState();
    _inspections = ExcelImporter.inspectWorkbook(widget.bytes);
    _configs = _inspections
        .map((s) => SheetImportConfig(
              sheetName: s.name,
              role: s.suggestedRole,
              dateHeaderRow: s.suggestedDateHeaderRow,
              habitNameCol: s.suggestedHabitNameCol,
              firstDataRow: s.suggestedFirstDataRow,
            ))
        .toList();
    _doneCtrl = TextEditingController(text: _tokenMap.doneTokens.join(', '));
    _missedCtrl = TextEditingController(text: _tokenMap.missedTokens.join(', '));
    _skipCtrl = TextEditingController(text: _tokenMap.skipTokens.join(', '));
  }

  @override
  void dispose() {
    _doneCtrl.dispose();
    _missedCtrl.dispose();
    _skipCtrl.dispose();
    super.dispose();
  }

  void _buildPreview() {
    final state = ref.read(appControllerProvider);
    _tokenMap = _tokenMap.copyWith(
      doneTokens: _splitTokens(_doneCtrl.text),
      missedTokens: _splitTokens(_missedCtrl.text),
      skipTokens: _splitTokens(_skipCtrl.text),
    );
    final plan = ExcelImporter.buildImportPlan(
      bytes: widget.bytes,
      configs: _configs,
      tokenMap: _tokenMap,
      existingHabits: state.habits,
      existingLogs: state.logs,
      existingJournalEntries: state.journalEntries,
      owner: state.currentOwner,
    );
    setState(() {
      _plan = plan;
      _step = 1;
    });
  }

  List<String> _splitTokens(String raw) => raw
      .split(',')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        _step == 0 ? 'Excel (.xlsx) Importer · Map Sheets' : 'Dry-Run Preview',
      ),
      content: SizedBox(
        width: 560,
        height: 440,
        child: _step == 0 ? _buildMappingStep() : _buildPreviewStep(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        if (_step == 1)
          TextButton(
            onPressed: () => setState(() => _step = 0),
            child: const Text('Back'),
          ),
        if (_step == 0)
          FilledButton(
            onPressed: _buildPreview,
            child: const Text('Preview Import'),
          )
        else
          FilledButton(
            onPressed: () async {
              final plan = _plan!;
              await ref
                  .read(appControllerProvider.notifier)
                  .commitImportPlan(plan);
              if (context.mounted) {
                Navigator.of(context)
                    .pop(plan.logs.length + plan.journalEntries.length);
              }
            },
            child: const Text('Commit Import'),
          ),
      ],
    );
  }

  Widget _buildMappingStep() {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < _configs.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _configs[i].sheetName,
                              style: const TextStyle(fontWeight: FontWeight.w500),
                            ),
                            Text(
                              '${_inspections[i].rowCount} rows × ${_inspections[i].colCount} cols',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      DropdownButton<ImportSheetRole>(
                        value: _configs[i].role,
                        items: const [
                          DropdownMenuItem(
                            value: ImportSheetRole.habitMatrix,
                            child: Text('Habit Matrix'),
                          ),
                          DropdownMenuItem(
                            value: ImportSheetRole.journal,
                            child: Text('Journal'),
                          ),
                          DropdownMenuItem(
                            value: ImportSheetRole.skip,
                            child: Text('Skip'),
                          ),
                        ],
                        onChanged: (role) {
                          if (role == null) return;
                          setState(() {
                            _configs[i] = _configs[i].copyWith(role: role);
                          });
                        },
                      ),
                    ],
                  ),
                  if (_configs[i].role != ImportSheetRole.skip) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        SizedBox(
                          width: 112,
                          child: TextFormField(
                            key: ValueKey(
                              '${_configs[i].sheetName}_hdr_${_configs[i].role.name}',
                            ),
                            initialValue: '${_configs[i].dateHeaderRow + 1}',
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText:
                                  _configs[i].role == ImportSheetRole.habitMatrix
                                      ? 'Date row'
                                      : 'Header row',
                            ),
                            onChanged: (v) {
                              final row = _parseOneBased(v);
                              if (row != null) {
                                _configs[i] = _configs[i]
                                    .copyWith(dateHeaderRow: row);
                              }
                            },
                          ),
                        ),
                        SizedBox(
                          width: 112,
                          child: TextFormField(
                            key: ValueKey(
                              '${_configs[i].sheetName}_data_${_configs[i].role.name}',
                            ),
                            initialValue: '${_configs[i].firstDataRow + 1}',
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'First data row',
                            ),
                            onChanged: (v) {
                              final row = _parseOneBased(v);
                              if (row != null) {
                                _configs[i] = _configs[i]
                                    .copyWith(firstDataRow: row);
                              }
                            },
                          ),
                        ),
                        if (_configs[i].role == ImportSheetRole.habitMatrix)
                          SizedBox(
                            width: 112,
                            child: TextFormField(
                              key: ValueKey('${_configs[i].sheetName}_hcol'),
                              initialValue:
                                  _colIndexToLabel(_configs[i].habitNameCol),
                              decoration: const InputDecoration(
                                labelText: 'Habit col',
                                hintText: 'A or 1',
                              ),
                              onChanged: (v) {
                                final col = _parseColRef(v);
                                if (col != null) {
                                  _configs[i] = _configs[i]
                                      .copyWith(habitNameCol: col);
                                }
                              },
                            ),
                          ),
                        if (_configs[i].role == ImportSheetRole.journal) ...[
                          SizedBox(
                            width: 96,
                            child: TextFormField(
                              key: ValueKey('${_configs[i].sheetName}_jdcol'),
                              initialValue:
                                  _colIndexToLabel(_configs[i].journalDateCol),
                              decoration: const InputDecoration(
                                labelText: 'Date col',
                                hintText: 'A or 1',
                              ),
                              onChanged: (v) {
                                final col = _parseColRef(v);
                                if (col != null) {
                                  _configs[i] = _configs[i]
                                      .copyWith(journalDateCol: col);
                                }
                              },
                            ),
                          ),
                          SizedBox(
                            width: 96,
                            child: TextFormField(
                              key: ValueKey('${_configs[i].sheetName}_jbcol'),
                              initialValue:
                                  _colIndexToLabel(_configs[i].journalBodyCol),
                              decoration: const InputDecoration(
                                labelText: 'Body col',
                                hintText: 'B or 2',
                              ),
                              onChanged: (v) {
                                final col = _parseColRef(v);
                                if (col != null) {
                                  _configs[i] = _configs[i]
                                      .copyWith(journalBodyCol: col);
                                }
                              },
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ],
              ),
            ),
          const Divider(),
          const Text('Cell Token Parser (comma-separated, case-insensitive)'),
          const SizedBox(height: 8),
          TextField(
            controller: _doneCtrl,
            decoration: const InputDecoration(labelText: 'Done tokens'),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _missedCtrl,
            decoration: const InputDecoration(labelText: 'Missed tokens'),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _skipCtrl,
            decoration: const InputDecoration(labelText: 'Skip / Rest tokens'),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<UnparseableBehavior>(
            initialValue: _tokenMap.unparseableBehavior,
            decoration:
                const InputDecoration(labelText: 'Mixed / text cells default'),
            items: const [
              DropdownMenuItem(
                value: UnparseableBehavior.doneWithNote,
                child: Text('Mark Done and save text as note'),
              ),
              DropdownMenuItem(
                value: UnparseableBehavior.skipWithNote,
                child: Text('Mark Skip and save text as note'),
              ),
              DropdownMenuItem(
                value: UnparseableBehavior.ignore,
                child: Text('Ignore'),
              ),
            ],
            onChanged: (v) {
              if (v != null) {
                setState(() =>
                    _tokenMap = _tokenMap.copyWith(unparseableBehavior: v));
              }
            },
          ),
        ],
      ),
    );
  }

  int? _parseOneBased(String raw) {
    final parsed = int.tryParse(raw.trim());
    if (parsed == null || parsed < 1) return null;
    return parsed - 1;
  }

  /// Parses a column letter (`A`, `B`, `AA`) or 1-based number (`1`, `2`) into 0-based index.
  int? _parseColRef(String raw) {
    final trimmed = raw.trim().toUpperCase();
    if (trimmed.isEmpty) return null;
    final numeric = int.tryParse(trimmed);
    if (numeric != null && numeric >= 1) return numeric - 1;
    if (!RegExp(r'^[A-Z]+$').hasMatch(trimmed)) return null;
    var index = 0;
    for (final code in trimmed.codeUnits) {
      index = index * 26 + (code - 64);
    }
    return index - 1;
  }

  String _colIndexToLabel(int index) {
    var n = index + 1;
    final chars = <int>[];
    while (n > 0) {
      final rem = (n - 1) % 26;
      chars.add(65 + rem);
      n = (n - 1) ~/ 26;
    }
    return String.fromCharCodes(chars.reversed);
  }

  Widget _buildPreviewStep() {
    final p = _plan!;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Included tabs: ${p.includedTabs}'),
          Text('Date span: ${p.minDateKey ?? '—'} → ${p.maxDateKey ?? '—'}'),
          Text('New habits to create: ${p.newHabits.length}'),
          Text('Existing habits matched: ${p.matchedHabitNames.length}'),
          const Divider(),
          Text('Done cells: ${p.doneCount}'),
          Text('Missed cells: ${p.missedCount}'),
          Text('Skip cells: ${p.skipCount}'),
          Text('Notes preserved: ${p.noteCount}'),
          Text('Journal entries: ${p.journalEntries.length}'),
          if (p.unparseableCells.isNotEmpty) ...[
            const Divider(),
            Text(
              'Text cells preserved as notes (${p.unparseableCells.length}):',
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 6),
            for (final u in p.unparseableCells.take(12))
              Text(
                '• [${u.sheetName}] ${u.habitName} (${u.dateKey}): "${u.rawValue}"',
                style: Theme.of(context).textTheme.bodySmall,
              ),
          ],
        ],
      ),
    );
  }
}
