import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/router.dart';
import 'app/theme.dart';
import 'core/state/app_controller.dart';
import 'domain/dates.dart';
import 'platform/home_widget_service.dart';
import 'platform/notification_service.dart';
import 'platform/url_strategy.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  configureUrlStrategy();
  if (kIsWeb) {
    SemanticsBinding.instance.ensureSemantics();
  }
  await NotificationService.initialize();
  runApp(const ProviderScope(child: HabitJournalApp()));
}

class HabitJournalApp extends ConsumerStatefulWidget {
  const HabitJournalApp({super.key});

  @override
  ConsumerState<HabitJournalApp> createState() => _HabitJournalAppState();
}

class _HabitJournalAppState extends ConsumerState<HabitJournalApp>
    with WidgetsBindingObserver {
  DateTime? _pausedAt;
  StreamSubscription<Uri?>? _widgetSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    NotificationService.setRouteHandler(_handleRoute);
    _widgetSub = HomeWidgetService.listenToClicks(onUri: _handleWidgetUri);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final pending = NotificationService.consumePendingRoute();
      if (pending != null) {
        _handleRoute(pending);
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    NotificationService.setRouteHandler(null);
    _widgetSub?.cancel();
    super.dispose();
  }

  void _handleRoute(String route) {
    if (!route.startsWith('/')) return;
    appRouter.go(route);
  }

  Future<void> _handleWidgetUri(Uri uri) async {
    if (uri.scheme != 'habitjournal') return;
    if (uri.host == 'toggle') {
      final habitId = uri.queryParameters['id'];
      final appState = ref.read(appControllerProvider);
      if (habitId != null && habitId.isNotEmpty && !appState.isLocked) {
        await ref
            .read(appControllerProvider.notifier)
            .toggleDone(habitId, LocalDate.todayKey());
      }
      _handleRoute('/today');
    } else if (uri.host == 'open') {
      final route = uri.queryParameters['route'];
      _handleRoute(
        (route != null && route.startsWith('/')) ? route : '/today',
      );
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = ref.read(appControllerProvider.notifier);
    final appState = ref.read(appControllerProvider);
    if (state == AppLifecycleState.paused) {
      _pausedAt = DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      if (_pausedAt != null &&
          DateTime.now().difference(_pausedAt!).inMinutes >=
              appState.appLockTimeoutMinutes) {
        controller.lockIfEnabled();
      }
      if (appState.sync.isSignedIn) {
        controller.syncNow(silent: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = ref.watch(appControllerProvider);
    return MaterialApp.router(
      title: 'Habit & Journal',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(Brightness.light),
      darkTheme: buildAppTheme(Brightness.dark),
      themeMode: appState.themeMode,
      routerConfig: appRouter,
    );
  }
}
