import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../effects/glitch_switcher.dart';

import '../features/attendance/attendance_screen.dart';
import '../features/dashboard/dashboard_screen.dart';
import '../features/habits/habits_screen.dart';
import '../features/placeholder/channel_screen.dart';
import '../features/planner/planner_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/stats/stats_screen.dart';
import '../features/timer/timer_screen.dart';
import '../features/showcase/showcase_screen.dart';
import 'app_shell.dart';
import 'destinations.dart';

/// One branch per destination, so each keeps its own stack and scroll
/// position (spec 19.1).
GoRouter buildRouter() => GoRouter(
  initialLocation: '/',
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => AppShell(shell: shell),
      branches: [
        for (var i = 0; i < destinations.length; i++)
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: destinations[i].path,
                pageBuilder: (context, state) =>
                    NoTransitionPage(child: _screenFor(i)),
                routes: i == 6
                    ? [
                        GoRoute(
                          path: 'showcase',
                          pageBuilder: (context, state) =>
                              ScanWipePage(child: const ShowcaseScreen()),
                        ),
                      ]
                    : const [],
              ),
            ],
          ),
      ],
    ),
  ],
);

Widget _screenFor(int i) => switch (i) {
  0 => const DashboardScreen(),
  1 => const HabitsScreen(),
  2 => const PlannerScreen(),
  3 => const AttendanceScreen(),
  4 => const TimerScreen(),
  5 => const StatsScreen(),
  6 => const SettingsScreen(),
  _ => ChannelScreen(index: i),
};
