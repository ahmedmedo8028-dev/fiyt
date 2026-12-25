import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'core/theme/app_theme.dart';
import 'features/cardio/ui/cardio_page.dart';
import 'features/cardio/ui/hiit_page.dart';
import 'features/food/ui/add_food_page.dart';
import 'features/food/ui/create_food_page.dart';
import 'features/food/ui/food_diary_page.dart';
import 'features/food/ui/quick_add_page.dart';
import 'features/home/ui/home_page.dart';
import 'features/onboarding/ui/onboarding_route.dart';
import 'features/onboarding/ui/startup_gate.dart';
import 'features/progress/ui/progress_page.dart';
import 'features/settings/ui/settings_page.dart';
import 'features/steps/ui/steps_page.dart';
import 'features/workout/ui/active_workout_page.dart';
import 'features/workout/ui/exercise_picker_page.dart';
import 'features/workout/ui/plan_day_page.dart';
import 'features/workout/ui/hybrid_athlete_page.dart';
import 'features/workout/ui/split_picker_page.dart';
import 'features/workout/ui/week_builder_page.dart';
import 'features/workout/ui/workout_page.dart';

GoRoute _route(String path, Widget page) =>
    GoRoute(path: path, builder: (_, __) => page);

int _slotParam(GoRouterState s) =>
    int.tryParse(s.uri.queryParameters['slot'] ?? '') ?? 1;

final _router = GoRouter(
  initialLocation: '/',
  routes: [
    _route('/', const StartupGate()),
    _route('/onboarding', const OnboardingRoute()),
    _route('/settings', const SettingsPage()),
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => AppShell(shell: shell),
      branches: [
        StatefulShellBranch(routes: [_route('/home', const HomePage())]),
        StatefulShellBranch(routes: [
          GoRoute(
            path: '/food',
            builder: (_, __) => const FoodDiaryPage(),
            routes: [
              GoRoute(path: 'add', builder: (_, s) => AddFoodPage(slotNo: _slotParam(s))),
              GoRoute(path: 'quick-add', builder: (_, s) => QuickAddPage(slotNo: _slotParam(s))),
              GoRoute(
                path: 'create',
                builder: (_, s) =>
                    CreateFoodPage(initialName: s.uri.queryParameters['name'] ?? ''),
              ),
            ],
          ),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(
            path: '/workout',
            builder: (_, __) => const WorkoutPage(),
            routes: [
              _route('splits', const SplitPickerPage()),
              _route('hybrid', const HybridAthletePage()),
              GoRoute(
                path: 'week',
                builder: (_, s) => WeekBuilderPage(splitId: s.uri.queryParameters['split']),
              ),
              GoRoute(
                path: 'day/:id',
                builder: (_, s) => PlanDayPage(dayId: s.pathParameters['id']!),
              ),
              GoRoute(
                path: 'pick',
                builder: (_, s) => ExercisePickerPage(
                  dayId: s.uri.queryParameters['day'],
                  sessionId: s.uri.queryParameters['session'],
                  groupIds: (s.uri.queryParameters['groups'] ?? '')
                      .split(',')
                      .where((g) => g.isNotEmpty)
                      .toList(),
                ),
              ),
              GoRoute(
                path: 'session/:id',
                builder: (_, s) => ActiveWorkoutPage(sessionId: s.pathParameters['id']!),
              ),
            ],
          ),
        ]),
        StatefulShellBranch(routes: [_route('/steps', const StepsPage())]),
        StatefulShellBranch(routes: [
          GoRoute(
            path: '/cardio',
            builder: (_, __) => const CardioPage(),
            routes: [_route('hiit', const HiitPage())],
          ),
        ]),
        StatefulShellBranch(routes: [_route('/progress', const ProgressPage())]),
      ],
    ),
  ],
);

class FitnessApp extends StatelessWidget {
  const FitnessApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp.router(
        title: 'Fitness',
        theme: buildAppTheme(),
        routerConfig: _router,
      );
}

/// Bottom navigation: Home, Food, Workout, Steps, Cardio, Progress.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  static const _tabs = [
    (Icons.home_outlined, Icons.home, 'Home'),
    (Icons.restaurant_outlined, Icons.restaurant, 'Food'),
    (Icons.fitness_center_outlined, Icons.fitness_center, 'Workout'),
    (Icons.directions_walk_outlined, Icons.directions_walk, 'Steps'),
    (Icons.directions_run_outlined, Icons.directions_run, 'Cardio'),
    (Icons.show_chart_outlined, Icons.show_chart, 'Progress'),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
        body: shell,
        bottomNavigationBar: NavigationBarTheme(
          data: NavigationBarThemeData(
            backgroundColor: AppColors.surface,
            indicatorColor: AppColors.prussian,
            labelTextStyle: WidgetStatePropertyAll(
                Theme.of(context).textTheme.labelSmall?.copyWith(fontSize: 11)),
          ),
          child: NavigationBar(
            selectedIndex: shell.currentIndex,
            onDestinationSelected: (i) =>
                shell.goBranch(i, initialLocation: i == shell.currentIndex),
            destinations: [
              for (final (icon, selected, label) in _tabs)
                NavigationDestination(
                  icon: Icon(icon),
                  selectedIcon: Icon(selected),
                  label: label,
                ),
            ],
          ),
        ),
      );
}
