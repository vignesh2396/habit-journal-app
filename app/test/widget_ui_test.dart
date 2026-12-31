import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:habit_journal_app/app/app_shell.dart';
import 'package:habit_journal_app/core/db/app_database.dart';
import 'package:habit_journal_app/core/state/app_controller.dart';
import 'package:habit_journal_app/core/sync/sync_repository.dart';
import 'package:habit_journal_app/features/settings/settings_screen.dart';

ProviderScope _wrapWithMemoryDb(Widget child) {
  return ProviderScope(
    overrides: [
      appDatabaseProvider.overrideWith((ref) {
        final db = AppDatabase(NativeDatabase.memory());
        ref.onDispose(db.close);
        return db;
      }),
      syncRepositoryProvider.overrideWith(
        (ref) => SyncRepository(
          ref.watch(appDatabaseProvider),
          readToken: () async => null,
          saveToken: (_) async {},
        ),
      ),
    ],
    child: child,
  );
}

GoRouter _testRouter(Widget screen) => GoRouter(
      initialLocation: '/today',
      routes: [
        ShellRoute(
          builder: (_, _, child) => AppShell(child: child),
          routes: [
            GoRoute(path: '/today', builder: (_, _) => screen),
            GoRoute(path: '/matrix', builder: (_, _) => screen),
            GoRoute(path: '/journal', builder: (_, _) => screen),
            GoRoute(path: '/insights', builder: (_, _) => screen),
            GoRoute(path: '/settings', builder: (_, _) => const SettingsScreen()),
          ],
        ),
      ],
    );

void main() {
  testWidgets('AppLockOverlay rejects wrong PIN and unlocks on matching PIN', (tester) async {
    var unlocked = false;
    var bioCalled = false;

    await tester.pumpWidget(
      MaterialApp(
        home: AppLockOverlay(
          hasPin: true,
          onBiometricUnlock: () async {
            bioCalled = true;
            return true;
          },
          onPinUnlock: (pin) async {
            if (pin == '2468') {
              unlocked = true;
              return true;
            }
            return false;
          },
        ),
      ),
    );

    expect(find.text('Fallback PIN'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '1111');
    await tester.tap(find.text('Unlock with PIN'));
    await tester.pump();
    expect(find.text('Incorrect PIN. Try again.'), findsOneWidget);
    expect(unlocked, isFalse);

    await tester.enterText(find.byType(TextField), '2468');
    await tester.tap(find.text('Unlock with PIN'));
    await tester.pump();
    expect(unlocked, isTrue);
    expect(find.text('Incorrect PIN. Try again.'), findsNothing);

    await tester.tap(find.text('Unlock with Biometrics'));
    await tester.pump();
    expect(bioCalled, isTrue);
  });

  testWidgets('AppLockOverlay hides PIN field when no PIN is configured', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AppLockOverlay(
          hasPin: false,
          onBiometricUnlock: () async => true,
          onPinUnlock: (_) async => false,
        ),
      ),
    );

    expect(find.text('Fallback PIN'), findsNothing);
    expect(find.text('Unlock with Biometrics'), findsOneWidget);
  });

  testWidgets('AppShell uses NavigationBar on narrow viewport and NavigationRail on wide', (tester) async {
    final router = _testRouter(const Center(child: Text('Body')));
    addTearDown(router.dispose);

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _wrapWithMemoryDb(MaterialApp.router(routerConfig: router)),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);

    tester.view.physicalSize = const Size(1280, 800);
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
  });

  testWidgets('SettingsScreen renders all sections cleanly', (tester) async {
    final router = _testRouter(const SettingsScreen());
    addTearDown(router.dispose);

    tester.view.physicalSize = const Size(1280, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _wrapWithMemoryDb(MaterialApp.router(routerConfig: router)),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Settings & Data'), findsOneWidget);
    expect(find.text('Data Import & Export'), findsOneWidget);
    expect(find.text('PocketBase Sync'), findsOneWidget);
    expect(find.text('Daily Reminders'), findsOneWidget);
    expect(find.text('App Lock (Android)'), findsOneWidget);
    expect(find.text('Import .xlsx Wizard'), findsOneWidget);
  });
}
