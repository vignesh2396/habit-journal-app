import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../features/habit_detail/habit_detail_screen.dart';
import '../features/insights/insights_screen.dart';
import '../features/journal/journal_screen.dart';
import '../features/matrix/matrix_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/today/today_screen.dart';
import 'app_shell.dart';

final appRouter = GoRouter(
  initialLocation: '/today',
  routes: [
    ShellRoute(
      builder: (context, state, child) => AppShell(child: child),
      routes: [
        GoRoute(
          path: '/',
          redirect: (_, _) => '/today',
        ),
        GoRoute(
          path: '/demo',
          redirect: (_, _) => '/today',
        ),
        GoRoute(
          path: '/toggle',
          redirect: (_, _) => '/today',
        ),
        GoRoute(
          path: '/open',
          redirect: (_, _) => '/today',
        ),
        GoRoute(
          path: '/today',
          pageBuilder: (context, state) => const NoTransitionPage(
            child: TodayScreen(),
          ),
        ),
        GoRoute(
          path: '/matrix',
          pageBuilder: (context, state) => const NoTransitionPage(
            child: MatrixScreen(),
          ),
        ),
        GoRoute(
          path: '/journal',
          pageBuilder: (context, state) => const NoTransitionPage(
            child: JournalScreen(),
          ),
        ),
        GoRoute(
          path: '/journal/:date',
          pageBuilder: (context, state) => NoTransitionPage(
            child: JournalScreen(
              initialDateKey: state.pathParameters['date'],
            ),
          ),
        ),
        GoRoute(
          path: '/insights',
          pageBuilder: (context, state) => const NoTransitionPage(
            child: InsightsScreen(),
          ),
        ),
        GoRoute(
          path: '/settings',
          pageBuilder: (context, state) => const NoTransitionPage(
            child: SettingsScreen(),
          ),
        ),
        GoRoute(
          path: '/habit/:id',
          pageBuilder: (context, state) => MaterialPage(
            child: HabitDetailScreen(
              habitId: state.pathParameters['id']!,
            ),
          ),
        ),
        GoRoute(
          path: '/demo/habits/:id',
          pageBuilder: (context, state) => MaterialPage(
            child: HabitDetailScreen(
              habitId: state.pathParameters['id']!,
            ),
          ),
        ),
      ],
    ),
  ],
);
