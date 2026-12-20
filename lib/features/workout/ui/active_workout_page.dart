import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_card.dart';
import '../domain/workout_models.dart';
import '../domain/workout_providers.dart';

String _mmss(int seconds) =>
    '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

/// Log sets for a workout, with a rest timer that starts after every set.
class ActiveWorkoutPage extends ConsumerStatefulWidget {
  const ActiveWorkoutPage({super.key, required this.sessionId});

  final String sessionId;

  @override
  ConsumerState<ActiveWorkoutPage> createState() => _ActiveWorkoutPageState();
}

class _ActiveWorkoutPageState extends ConsumerState<ActiveWorkoutPage> {
  static const _defaultRest = 90;

  final _openedAt = DateTime.now();
  Timer? _ticker;
  int _elapsed = 0;
  int _rest = 0; // seconds left, 0 = no rest running

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        _elapsed = DateTime.now().difference(_openedAt).inSeconds;
        if (_rest > 0) _rest--;
      });
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _finish() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Finish workout?'),
        content: const Text('Your sets are saved. You can start another workout any time.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep going')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Finish'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await ref.read(workoutRepositoryProvider).finishSession(widget.sessionId,
        durationMin: (_elapsed / 60).ceil().clamp(1, 600));
    if (mounted) context.go('/workout');
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final session = ref.watch(sessionProvider(widget.sessionId));
    return Scaffold(
      appBar: AppBar(
        title: Text(session.maybeWhen(data: (s) => s?.name, orElse: () => null) ?? 'Workout'),
        backgroundColor: AppColors.background,
        surfaceTintColor: Colors.transparent,
        actions: [
          Center(
              child: Text(_mmss(_elapsed),
                  style: text.titleSmall?.copyWith(color: AppColors.muted))),
          TextButton(onPressed: _finish, child: const Text('Finish')),
        ],
      ),
      body: SafeArea(
        child: session.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('Could not open the workout: $e')),
          data: (s) {
            if (s == null) return const Center(child: Text('Workout not found'));
            return Column(children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    if (s.exercises.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text('No exercises yet. Add the first one below.',
                            style: text.bodyMedium?.copyWith(color: AppColors.muted)),
                      ),
                    for (final x in s.exercises) ...[
                      _ExerciseCard(
                        key: ValueKey(x.id),
                        sessionId: s.id,
                        exercise: x,
                        onSetLogged: () => setState(() => _rest = _defaultRest),
                      ),
                      const SizedBox(height: 12),
                    ],
                    OutlinedButton.icon(
                      onPressed: () => context.push('/workout/pick?session=${s.id}'),
                      icon: const Icon(Icons.add),
                      label: const Text('Add exercise'),
                    ),
                  ],
                ),
              ),
              if (_rest > 0)
                Container(
                  padding: const EdgeInsets.fromLTRB(20, 10, 12, 10),
                  decoration: const BoxDecoration(
                    color: AppColors.surface,
                    border: Border(top: BorderSide(color: AppColors.border)),
                  ),
                  child: Row(children: [
                    const Icon(Icons.timer_outlined, color: AppColors.accentText),
                    const SizedBox(width: 8),
                    Expanded(child: Text('Rest ${_mmss(_rest)}', style: text.titleMedium)),
                    TextButton(
                        onPressed: () => setState(() => _rest += 15), child: const Text('+15 s')),
                    TextButton(onPressed: () => setState(() => _rest = 0), child: const Text('Skip')),
                  ]),
                ),
            ]);
          },
        ),
      ),
    );
  }
}

class _ExerciseCard extends ConsumerStatefulWidget {
  const _ExerciseCard({
    super.key,
    required this.sessionId,
    required this.exercise,
    required this.onSetLogged,
  });

  final String sessionId;
  final SessionExerciseView exercise;
  final VoidCallback onSetLogged;

  @override
  ConsumerState<_ExerciseCard> createState() => _ExerciseCardState();
}

class _ExerciseCardState extends ConsumerState<_ExerciseCard> {
  final _weight = TextEditingController();
  final _reps = TextEditingController();
  bool _warmup = false;
  String? _lastTime; // "Last time: 60 kg × 8"

  @override
  void initState() {
    super.initState();
    _prefill();
  }

  @override
  void dispose() {
    _weight.dispose();
    _reps.dispose();
    super.dispose();
  }

  static String _num(double v) => v == v.roundToDouble() ? '${v.round()}' : '$v';

  /// Start from the previous workout's top set so you only change what moved.
  Future<void> _prefill() async {
    final last = await ref
        .read(workoutRepositoryProvider)
        .lastSet(widget.exercise.exerciseId, excludeSessionId: widget.sessionId);
    if (!mounted || last == null) return;
    setState(() {
      final w = last.weightKg;
      _lastTime = 'Last time: ${w == null ? 'BW' : '${_num(w)} kg'} × ${last.reps ?? 0}';
      if (_weight.text.isEmpty && w != null) _weight.text = _num(w);
      if (_reps.text.isEmpty && last.reps != null) _reps.text = '${last.reps}';
    });
  }

  Future<void> _addSet() async {
    final reps = int.tryParse(_reps.text.trim());
    final weight = double.tryParse(_weight.text.trim());
    if (reps == null || reps <= 0) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Enter the number of reps.')));
      return;
    }
    final pr = await ref.read(workoutRepositoryProvider).addSet(
          widget.exercise.id,
          reps: reps,
          weightKg: weight,
          isWarmup: _warmup,
        );
    if (!mounted) return;
    if (pr) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('New personal record!')));
    }
    if (!_warmup) widget.onSetLogged();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(color: AppColors.muted);
    final x = widget.exercise;
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(x.name, style: text.titleSmall),
        if (_lastTime != null) Text(_lastTime!, style: muted),
        const SizedBox(height: 8),
        for (final s in x.sets)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(children: [
              SizedBox(width: 56, child: Text(s.isWarmup ? 'Warm-up' : 'Set ${s.setNo}', style: muted)),
              Expanded(child: Text(s.text)),
              if (s.isPr) const Icon(Icons.emoji_events_outlined, size: 18, color: AppColors.warning),
              IconButton(
                tooltip: 'Remove set',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.close, size: 18),
                onPressed: () => ref.read(workoutRepositoryProvider).removeSet(s.id),
              ),
            ]),
          ),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: _field(_weight, 'kg')),
          const SizedBox(width: 8),
          Expanded(child: _field(_reps, 'reps', digitsOnly: true)),
          const SizedBox(width: 8),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(72, 52)),
            onPressed: _addSet,
            child: const Text('Add'),
          ),
        ]),
        Align(
          alignment: Alignment.centerLeft,
          child: FilterChip(
            label: const Text('Warm-up set'),
            selected: _warmup,
            onSelected: (v) => setState(() => _warmup = v),
          ),
        ),
      ]),
    );
  }

  Widget _field(TextEditingController c, String label, {bool digitsOnly = false}) => TextField(
        controller: c,
        keyboardType: TextInputType.numberWithOptions(decimal: !digitsOnly),
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(digitsOnly ? r'[0-9]' : r'[0-9.]')),
        ],
        decoration: InputDecoration(labelText: label),
      );
}
