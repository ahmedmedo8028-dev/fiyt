import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_card.dart';
import '../domain/workout_models.dart';
import '../domain/workout_providers.dart';

/// Edit one day of the weekly plan: name, rest day, exercises and their targets.
class PlanDayPage extends ConsumerWidget {
  const PlanDayPage({super.key, required this.dayId});

  final String dayId;

  Future<void> _rename(BuildContext context, WidgetRef ref, PlanDayInfo day) async {
    final c = TextEditingController(text: day.label);
    final name = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Day name'),
        content: TextField(controller: c, autofocus: true, textCapitalization: TextCapitalization.words),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () => Navigator.pop(d, c.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    c.dispose();
    if (name == null || name.trim().isEmpty) return;
    await ref.read(workoutRepositoryProvider).updateDay(day.id, label: name);
  }

  Future<void> _editTarget(BuildContext context, WidgetRef ref, DayExercise x) async {
    final sets = TextEditingController(text: '${x.targetSets ?? 3}');
    final min = TextEditingController(text: '${x.repMin ?? 8}');
    final max = TextEditingController(text: '${x.repMax ?? 12}');
    Widget field(String label, TextEditingController c) => Expanded(
          child: TextField(
            controller: c,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: label),
          ),
        );
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(x.name),
        content: Row(children: [
          field('Sets', sets),
          const SizedBox(width: 8),
          field('Min reps', min),
          const SizedBox(width: 8),
          field('Max reps', max),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    final s = int.tryParse(sets.text), lo = int.tryParse(min.text), hi = int.tryParse(max.text);
    sets.dispose();
    min.dispose();
    max.dispose();
    if (ok != true || !context.mounted) return;
    if (s == null || lo == null || hi == null || s < 1 || lo < 1 || hi < lo) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Enter sets and reps. Max reps must be at least min reps.')));
      return;
    }
    await ref.read(workoutRepositoryProvider).updateTarget(x.id, sets: s, repMin: lo, repMax: hi);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(color: AppColors.muted);
    final plan = ref.watch(weekPlanProvider).maybeWhen(data: (p) => p, orElse: () => null);
    final day = plan?.days.where((d) => d.id == dayId).firstOrNull;
    final exercises = ref
        .watch(dayExercisesProvider(dayId))
        .maybeWhen(data: (d) => d, orElse: () => const <DayExercise>[]);

    return Scaffold(
      appBar: AppBar(
        title: Text(day?.weekdayName ?? 'Day'),
        backgroundColor: AppColors.background,
        surfaceTintColor: Colors.transparent,
      ),
      body: SafeArea(
        child: day == null
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Row(children: [
                    Expanded(child: Text(day.label, style: text.headlineSmall)),
                    IconButton(
                      tooltip: 'Rename day',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () => _rename(context, ref, day),
                    ),
                  ]),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Rest day'),
                    value: day.isRest,
                    onChanged: (v) =>
                        ref.read(workoutRepositoryProvider).updateDay(day.id, isRest: v),
                  ),
                  if (day.isRest)
                    Text('Exercises are kept, but this day shows as a rest day.', style: muted),
                  const SizedBox(height: 8),
                  Text('Exercises', style: text.titleSmall),
                  const SizedBox(height: 8),
                  if (exercises.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text('No exercises yet.', style: muted),
                    ),
                  for (final x in exercises) ...[
                    AppCard(
                      onTap: () => _editTarget(context, ref, x),
                      child: Row(children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(x.name, style: text.titleSmall),
                            Text(
                                [if (x.equipment != null) x.equipment!, x.target]
                                    .where((e) => e.isNotEmpty)
                                    .join(' · '),
                                style: muted),
                          ]),
                        ),
                        IconButton(
                          tooltip: 'Remove',
                          icon: const Icon(Icons.close, size: 20),
                          onPressed: () =>
                              ref.read(workoutRepositoryProvider).removeDayExercise(x.id),
                        ),
                      ]),
                    ),
                    const SizedBox(height: 8),
                  ],
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    onPressed: () => context.push(
                        '/workout/pick?day=${day.id}&groups=${day.muscleGroupIds.join(',')}'),
                    icon: const Icon(Icons.add),
                    label: const Text('Add exercise'),
                  ),
                ],
              ),
      ),
    );
  }
}
