import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/state/app_controller.dart';
import '../../domain/models/domain_models.dart';
import 'status_glyphs.dart';

/// Clean hamburger overflow menu matching the captured open menu state
/// (`capture/states/state-1.png` and `capture/states-390/state-1.png`):
/// - Add
/// - Tools > (submenu: Matrix, Journal, Insights, Settings & Data)
/// - Help
/// - Sign In / Sync (or Logout when signed in)
class HeaderMenuButton extends ConsumerWidget {
  const HeaderMenuButton({super.key, this.onAddHabit});

  final VoidCallback? onAddHabit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appState = ref.watch(appControllerProvider);
    final controller = ref.read(appControllerProvider.notifier);

    return MenuAnchor(
      alignmentOffset: const Offset(-96, 4),
      style: MenuStyle(
        backgroundColor:
            WidgetStatePropertyAll(Theme.of(context).colorScheme.surface),
        elevation: const WidgetStatePropertyAll(3),
        shadowColor: const WidgetStatePropertyAll(AppTokens.lightShadow),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTokens.cardRadius),
          ),
        ),
        padding: const WidgetStatePropertyAll(EdgeInsets.zero),
      ),
      builder: (context, menuController, child) {
        void toggleMenu() {
          if (menuController.isOpen) {
            menuController.close();
          } else {
            menuController.open();
          }
        }

        return Semantics(
          container: true,
          button: true,
          excludeSemantics: true,
          label: 'menu',
          expanded: menuController.isOpen,
          onTap: toggleMenu,
          child: SizedBox(
            width: 32,
            height: 32,
            child: IconButton(
              padding: EdgeInsets.zero,
              tooltip: 'menu',
              icon: Icon(
                Icons.menu,
                size: 24,
                color: Theme.of(context).colorScheme.onSurface,
              ),
              onPressed: toggleMenu,
            ),
          ),
        );
      },
      menuChildren: [
        _menuItem(
          label: 'Add',
          onPressed: () async {
            if (onAddHabit != null) {
              onAddHabit!();
              return;
            }
            final res = await showDialog<Map<String, dynamic>>(
              context: context,
              builder: (_) => const HabitEditorDialog(),
            );
            if (res != null) {
              await controller.createHabit(
                name: res['name'] as String,
                description: res['description'] as String,
                colorHex: res['colorHex'] as String,
                scheduleType: res['scheduleType'] as ScheduleType,
                scheduleDays: res['scheduleDays'] as List<int>,
                targetPerWeek: res['targetPerWeek'] as int,
                reminderTime: res['reminderTime'] as String?,
              );
            }
          },
        ),
        const Divider(height: 1),
        SubmenuButton(
          style: ButtonStyle(
            minimumSize: const WidgetStatePropertyAll(Size(136, 40)),
            padding: const WidgetStatePropertyAll(
              EdgeInsets.symmetric(horizontal: 16),
            ),
            textStyle: const WidgetStatePropertyAll(
              TextStyle(fontFamily: 'Roboto', fontSize: 14, fontWeight: FontWeight.w400),
            ),
          ),
          menuChildren: [
            _menuItem(label: 'Matrix', onPressed: () => context.go('/matrix')),
            _menuItem(label: 'Journal', onPressed: () => context.go('/journal')),
            _menuItem(label: 'Insights', onPressed: () => context.go('/insights')),
            _menuItem(
              label: 'Import / Export',
              onPressed: () => context.go('/settings'),
            ),
            _menuItem(
              label: appState.themeMode == ThemeMode.dark
                  ? 'Light Theme'
                  : 'Dark Theme',
              onPressed: () => controller.setThemeMode(
                appState.themeMode == ThemeMode.dark
                    ? ThemeMode.light
                    : ThemeMode.dark,
              ),
            ),
          ],
          child: const Text('Tools'),
        ),
        const Divider(height: 1),
        _menuItem(
          label: 'Help',
          onPressed: () => showDialog<void>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Quick Tips'),
              content: const Text(
                '• Tap a day cell to toggle Done / Missed.\n'
                '• Long-press or right-click a cell to add a note or mark Skip / Rest.\n'
                '• Tap a habit name to open its Calendar, 3-Month Heatmap, Yearly Chart, and Notes.\n'
                '• Open Settings to import Excel (.xlsx) history, export backups, or connect PocketBase sync.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Got it'),
                ),
              ],
            ),
          ),
        ),
        const Divider(height: 1),
        _menuItem(
          label: appState.sync.isSignedIn ? 'Logout' : 'Sync',
          onPressed: () async {
            if (appState.sync.isSignedIn) {
              await controller.signOutPocketBase();
            } else {
              context.go('/settings');
            }
          },
        ),
      ],
    );
  }

  Widget _menuItem({required String label, required VoidCallback onPressed}) {
    return MenuItemButton(
      style: const ButtonStyle(
        minimumSize: WidgetStatePropertyAll(Size(136, 40)),
        padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 16)),
        textStyle: WidgetStatePropertyAll(
          TextStyle(
            fontFamily: 'Roboto',
            fontSize: 14,
            fontWeight: FontWeight.w400,
          ),
        ),
      ),
      onPressed: onPressed,
      child: Text(label),
    );
  }
}
