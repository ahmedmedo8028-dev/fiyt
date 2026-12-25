import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_card.dart';
import '../domain/workout_models.dart';
import '../domain/workout_providers.dart';

/// Starts (or resumes) a workout and opens the logger.
Future<void> startWorkout(BuildContext context, WidgetRef ref,
    {String? planDayId, String? name}) async {
  final id = await ref
      .read(workoutRepositoryProvider)
      .startSession(day: DateTime.now(), planDayId: planDayId, name: name ?? 'Workout');
  if (context.mounted) context.push('/workout/session/$id');
}

class WorkoutPage extends ConsumerWidget {
  const WorkoutPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final week = ref.watch(weekPlanProvider);
    return Scaffold(
      body: SafeArea(
        child: week.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('Could not load your plan: $e')),
          data: (plan) => ListView(
            padding: const EdgeInsets.all(20),
            children: plan == null ? _noPlan(context, ref) : _week(context, ref, plan),
          ),
        ),
      ),
    );
  }

  List<Widget> _noPlan(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    return [
      Text('Workout', style: text.headlineSmall),
      const SizedBox(height: 16),
      AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('No plan yet', style: text.titleMedium),
          const SizedBox(height: 4),
          Text('Pick a split and your week fills in: Push, Pull, Legs and rest days.',
              style: text.bodyMedium?.copyWith(color: AppColors.muted)),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: () => context.push('/workout/splits'),
            child: const Text('Choose a workout split'),
          ),
        ]),
      ),
      const SizedBox(height: 12),
      OutlinedButton(
        onPressed: () => startWorkout(context, ref),
        child: const Text('Start an empty workout'),
      ),
    ];
  }

  List<Widget> _week(BuildContext context, WidgetRef ref, WeekPlan plan) {
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(color: AppColors.muted);
    final todayNo = DateTime.now().weekday;
    final today = plan.dayFor(todayNo);

    Widget todayCard() {
      if (today == null) return const SizedBox.shrink();
      if (today.isRest) {
        return AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Today', style: muted),
            Text('Rest day', style: text.titleMedium),
            Text('Recovery is part of the plan.', style: muted),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () => startWorkout(context, ref),
              child: const Text('Train anyway'),
            ),
          ]),
        );
      }
      final empty = today.exerciseCount == 0;
      return AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Today', style: muted),
          Text(today.label, style: text.titleMedium),
          Text(empty ? 'No exercises yet' : '${today.exerciseCount} exercises', style: muted),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: empty
                ? () => context.push('/workout/day/${today.id}')
                : () => startWorkout(context, ref, planDayId: today.id, name: today.label),
            child: Text(empty ? 'Add exercises' : 'Start workout'),
          ),
        ]),
      );
    }

    return [
      Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Workout', style: text.headlineSmall),
            Text(plan.splitName ?? 'Hybrid / custom week', style: muted),
          ]),
        ),
        TextButton(
          onPressed: () => context.push('/workout/week'),
          child: const Text('Edit week'),
        ),
        TextButton(
          onPressed: () => context.push('/workout/splits'),
          child: const Text('Change split'),
        ),
      ]),
      const SizedBox(height: 16),
      todayCard(),
      const SizedBox(height: 20),
      Text('Your week', style: text.titleSmall),
      const SizedBox(height: 8),
      for (final d in plan.days) ...[
        AppCard(
          onTap: () => context.push('/workout/day/${d.id}'),
          child: Row(children: [
            SizedBox(
              width: 96,
              child: Text(d.weekdayName,
                  style: text.bodyMedium?.copyWith(
                      color: d.weekday == todayNo ? AppColors.accentText : AppColors.muted,
                      fontWeight: d.weekday == todayNo ? FontWeight.w600 : null)),
            ),
            Expanded(
              child: Text(d.label,
                  style: text.titleSmall?.copyWith(
                      color: d.isRest ? AppColors.muted : AppColors.text)),
            ),
            Text(d.isRest ? 'Rest' : '${d.exerciseCount} ex.', style: muted),
            const Icon(Icons.chevron_right, color: AppColors.accentText),
          ]),
        ),
        const SizedBox(height: 8),
      ],
    ];
  }
}
