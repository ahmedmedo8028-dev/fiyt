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
    final result = await showDialog<_TargetResult>(
      context: context,
      builder: (_) => _TargetDialog(exercise: x),
    );
    if (result == null || !context.mounted) return;
    try {
      await ref.read(workoutRepositoryProvider).updateTarget(
            x.id,
            sets: result.sets,
            repMin: result.repMin,
            repMax: result.repMax,
            toFailure: result.toFailure,
            setTargets: result.setTargets,
          );
    } on ArgumentError catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${e.message}')));
      }
    }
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
                  if (!day.isRest && day.muscleGroupIds.isEmpty) ...[
                    const SizedBox(height: 4),
                    AppCard(
                      onTap: () => context.go('/cardio'),
                      child: Row(children: [
                        const Icon(Icons.directions_run, color: AppColors.accentText),
                        const SizedBox(width: 12),
                        Expanded(
                            child: Text(
                                'Endurance, Hyrox or sport day. Log the session in the '
                                'Cardio tab, and add strength work here if you want it.',
                                style: muted)),
                        const Icon(Icons.chevron_right, color: AppColors.accentText),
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

class _TargetResult {
  const _TargetResult({
    required this.sets,
    required this.repMin,
    required this.repMax,
    required this.toFailure,
    required this.setTargets,
  });

  final int sets, repMin;
  final int? repMax;
  final bool toFailure;
  final List<String>? setTargets;
}

/// Sets and reps for one exercise: a rep range (max can be Failure), or a different
/// rep target for every set (12 / 10 / 8 / F ...).
class _TargetDialog extends StatefulWidget {
  const _TargetDialog({required this.exercise});

  final DayExercise exercise;

  @override
  State<_TargetDialog> createState() => _TargetDialogState();
}

class _TargetDialogState extends State<_TargetDialog> {
  late final TextEditingController _sets;
  late final TextEditingController _min;
  late final TextEditingController _max;
  final _perSetControllers = <TextEditingController>[];
  late bool _failure;
  late bool _perSet;
  String? _error;

  @override
  void initState() {
    super.initState();
    final x = widget.exercise;
    _sets = TextEditingController(text: '${x.targetSets ?? 3}');
    _min = TextEditingController(text: '${x.repMin ?? 8}');
    _max = TextEditingController(text: '${x.repMax ?? 12}');
    _failure = x.toFailure;
    _perSet = x.setTargets.isNotEmpty;
    _syncPerSet(initial: x.setTargets);
  }

  @override
  void dispose() {
    _sets.dispose();
    _min.dispose();
    _max.dispose();
    for (final c in _perSetControllers) {
      c.dispose();
    }
    super.dispose();
  }

  int get _setCount => (int.tryParse(_sets.text) ?? 0).clamp(0, 20).toInt();

  /// Keeps one field per set; new fields start from the min reps.
  void _syncPerSet({List<String> initial = const []}) {
    final n = _setCount;
    while (_perSetControllers.length > n) {
      _perSetControllers.removeLast().dispose();
    }
    while (_perSetControllers.length < n) {
      final i = _perSetControllers.length;
      _perSetControllers.add(TextEditingController(
          text: i < initial.length ? initial[i] : (_min.text.isEmpty ? '10' : _min.text)));
    }
  }

  void _save() {
    final sets = int.tryParse(_sets.text);
    if (sets == null || sets < 1 || sets > 20) {
      setState(() => _error = 'Enter 1 to 20 sets.');
      return;
    }
    if (_perSet) {
      final targets = [for (final c in _perSetControllers) c.text];
      if (targets.any((t) => normalizeSetTarget(t) == null)) {
        setState(() => _error = 'Each set needs a number of reps, or F for failure.');
        return;
      }
      Navigator.pop(
          context,
          _TargetResult(
              sets: sets,
              repMin: 1,
              repMax: null,
              toFailure: false,
              setTargets: [for (final t in targets) normalizeSetTarget(t)!]));
      return;
    }
    final lo = int.tryParse(_min.text);
    final hi = int.tryParse(_max.text);
    if (lo == null || lo < 1 || (!_failure && (hi == null || hi < lo))) {
      setState(() => _error = 'Max reps must be at least min reps, or switch on Failure.');
      return;
    }
    Navigator.pop(
        context,
        _TargetResult(
            sets: sets, repMin: lo, repMax: _failure ? null : hi, toFailure: _failure, setTargets: null));
  }

  Widget _field(String label, TextEditingController c, {bool enabled = true, ValueChanged<String>? onChanged}) =>
      TextField(
        controller: c,
        enabled: enabled,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(labelText: label),
        onChanged: onChanged,
      );

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.muted);
    return AlertDialog(
      title: Text(widget.exercise.name),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            width: 120,
            child: _field('Sets', _sets, onChanged: (_) => setState(() => _syncPerSet())),
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Different reps for each set'),
            subtitle: Text('So you can compare every set with last week', style: muted),
            value: _perSet,
            onChanged: (v) => setState(() {
              _perSet = v;
              _syncPerSet();
            }),
          ),
          if (_perSet) ...[
            for (var i = 0; i < _perSetControllers.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: TextField(
                  controller: _perSetControllers[i],
                  decoration: InputDecoration(labelText: 'Set ${i + 1} reps (number or F)'),
                ),
              ),
          ] else ...[
            Row(children: [
              Expanded(child: _field('Min reps', _min)),
              const SizedBox(width: 8),
              Expanded(child: _field('Max reps', _max, enabled: !_failure)),
            ]),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Max reps: Failure (F)'),
              value: _failure,
              onChanged: (v) => setState(() => _failure = v),
            ),
          ],
          if (_error != null)
            Text(_error!, style: muted?.copyWith(color: AppColors.warning)),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
          onPressed: _save,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
