import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/state/app_controller.dart';
import '../features/journal/journal_screen.dart';
import 'theme.dart';

/// Responsive Material 3 navigation shell:
/// - Wide viewports (>= 900px): NavigationRail + optional Journal split pane
/// - Mobile viewports (< 900px): Bottom NavigationBar
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.child});

  final Widget child;

  int _indexForLocation(String location) {
    if (location.startsWith('/matrix')) return 1;
    if (location.startsWith('/journal')) return 2;
    if (location.startsWith('/insights')) return 3;
    if (location.startsWith('/settings')) return 4;
    return 0;
  }

  void _goToIndex(BuildContext context, int idx) {
    switch (idx) {
      case 0:
        context.go('/today');
      case 1:
        context.go('/matrix');
      case 2:
        context.go('/journal');
      case 3:
        context.go('/insights');
      case 4:
        context.go('/settings');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appControllerProvider);
    final location = GoRouterState.of(context).uri.path;
    final selectedIndex = _indexForLocation(location);
    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= AppTokens.navRailBreakpoint;
    final showSplitJournal = isWide &&
        state.showJournalSplitPane &&
        (selectedIndex == 0 || selectedIndex == 1);

    if (state.isLocked) {
      final controller = ref.read(appControllerProvider.notifier);
      return AppLockOverlay(
        hasPin: state.hasAppLockPin,
        onBiometricUnlock: () => controller.unlockApp(),
        onPinUnlock: (pin) => controller.unlockApp(pin: pin),
      );
    }

    final navPrimary = Theme.of(context).colorScheme.primary;
    final navMuted = Theme.of(context).colorScheme.onSurfaceVariant;

    if (isWide) {
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: selectedIndex,
              labelType: NavigationRailLabelType.all,
              onDestinationSelected: (i) => _goToIndex(context, i),
              destinations: [
                NavigationRailDestination(
                  icon: Icon(Icons.check_circle_outline, color: navMuted),
                  selectedIcon: Icon(Icons.check_circle, color: navPrimary),
                  label: const Text('Today'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.grid_on_outlined, color: navMuted),
                  selectedIcon: Icon(Icons.grid_on, color: navPrimary),
                  label: const Text('Matrix'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.book_outlined, color: navMuted),
                  selectedIcon: Icon(Icons.book, color: navPrimary),
                  label: const Text('Journal'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.insights_outlined, color: navMuted),
                  selectedIcon: Icon(Icons.insights, color: navPrimary),
                  label: const Text('Insights'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.settings_outlined, color: navMuted),
                  selectedIcon: Icon(Icons.settings, color: navPrimary),
                  label: const Text('Settings'),
                ),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(flex: 3, child: child),
            if (showSplitJournal) ...[
              const VerticalDivider(width: 1),
              const Expanded(
                flex: 2,
                child: JournalScreen(compact: true),
              ),
            ],
          ],
        ),
      );
    }

    final update = state.availableUpdate;
    final showUpdateBanner = update != null && location != '/settings';
    final mobileBody = showUpdateBanner
        ? SafeArea(
            bottom: false,
            child: Column(
              children: [
                Material(
                  color: Theme.of(context).colorScheme.primaryContainer,
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    child: Row(
                      children: [
                        Icon(
                          Icons.system_update_outlined,
                          size: 18,
                          color:
                              Theme.of(context).colorScheme.onPrimaryContainer,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Update ${update.tagName} available',
                            style: TextStyle(
                              fontSize: 13,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onPrimaryContainer,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () => context.go('/settings'),
                          child: const Text('Update'),
                        ),
                        IconButton(
                          tooltip: 'Dismiss',
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () => ref
                              .read(appControllerProvider.notifier)
                              .dismissAvailableUpdate(),
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(child: child),
              ],
            ),
          )
        : child;

    return Scaffold(
      body: mobileBody,
      bottomNavigationBar: NavigationBar(
        selectedIndex: selectedIndex,
        onDestinationSelected: (i) => _goToIndex(context, i),
        destinations: [
          NavigationDestination(
            icon: Icon(Icons.check_circle_outline, color: navMuted),
            selectedIcon: Icon(Icons.check_circle, color: navPrimary),
            label: 'Today',
          ),
          NavigationDestination(
            icon: Icon(Icons.grid_on_outlined, color: navMuted),
            selectedIcon: Icon(Icons.grid_on, color: navPrimary),
            label: 'Matrix',
          ),
          NavigationDestination(
            icon: Icon(Icons.book_outlined, color: navMuted),
            selectedIcon: Icon(Icons.book, color: navPrimary),
            label: 'Journal',
          ),
          NavigationDestination(
            icon: Icon(Icons.insights_outlined, color: navMuted),
            selectedIcon: Icon(Icons.insights, color: navPrimary),
            label: 'Insights',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined, color: navMuted),
            selectedIcon: Icon(Icons.settings, color: navPrimary),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}

class AppLockOverlay extends StatefulWidget {
  const AppLockOverlay({
    super.key,
    required this.hasPin,
    required this.onBiometricUnlock,
    required this.onPinUnlock,
  });

  final bool hasPin;
  final Future<bool> Function() onBiometricUnlock;
  final Future<bool> Function(String pin) onPinUnlock;

  @override
  State<AppLockOverlay> createState() => _AppLockOverlayState();
}

class _AppLockOverlayState extends State<AppLockOverlay> {
  final _pinCtrl = TextEditingController();
  bool _checking = false;
  String? _errorText;

  @override
  void dispose() {
    _pinCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitPin() async {
    final pin = _pinCtrl.text.trim();
    if (pin.isEmpty || _checking) return;
    setState(() {
      _checking = true;
      _errorText = null;
    });
    final ok = await widget.onPinUnlock(pin);
    if (!mounted) return;
    if (!ok) {
      _pinCtrl.clear();
      setState(() {
        _checking = false;
        _errorText = 'Incorrect PIN. Try again.';
      });
    } else {
      setState(() => _checking = false);
    }
  }

  Future<void> _unlockBiometric() async {
    if (_checking) return;
    setState(() {
      _checking = true;
      _errorText = null;
    });
    final ok = await widget.onBiometricUnlock();
    if (!mounted) return;
    setState(() {
      _checking = false;
      if (!ok) _errorText = 'Authentication cancelled or failed.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: BeaverCard(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(Icons.lock_outline, size: 40),
                const SizedBox(height: 12),
                Text(
                  'App Locked',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _checking ? null : _unlockBiometric,
                  icon: const Icon(Icons.fingerprint),
                  label: const Text('Unlock with Biometrics'),
                ),
                if (widget.hasPin) ...[
                  const SizedBox(height: 16),
                  const Divider(),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _pinCtrl,
                    obscureText: true,
                    keyboardType: TextInputType.number,
                    maxLength: 8,
                    decoration: const InputDecoration(
                      labelText: 'Fallback PIN',
                      counterText: '',
                    ),
                    onSubmitted: (_) => _submitPin(),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton(
                    onPressed: _checking ? null : _submitPin,
                    child: const Text('Unlock with PIN'),
                  ),
                ],
                if (_errorText != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _errorText!,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
