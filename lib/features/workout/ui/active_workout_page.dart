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
  bool _failure = false;
  bool _prefilled = false;

  @override
  void dispose() {
    _weight.dispose();
    _reps.dispose();
    super.dispose();
  }

  static String _num(double v) => v == v.roundToDouble() ? '${v.round()}' : '$v';

  static String _prevText(PreviousSet p) {
    final w = p.weightKg;
    final reps = '${p.reps ?? 0}${p.toFailure ? 'F' : ''}';
    return w == null || w == 0 ? reps : '${_num(w)}×$reps';
  }

  /// Fills kg and reps from what you did in the same set number last time
  /// (or your last set when this workout has more sets than last time).
  void _prefillFrom(List<PreviousSet> prev, int workingSetIndex) {
    if (prev.isEmpty) return;
    final p = workingSetIndex < prev.length ? prev[workingSetIndex] : prev.last;
    final w = p.weightKg;
    _weight.text = w == null ? '' : _num(w);
    _reps.text = p.reps == null ? '' : '${p.reps}';
  }

  int get _workingLogged => widget.exercise.sets.where((s) => !s.isWarmup).length;

  Future<void> _addSet(List<PreviousSet> prev) async {
    final reps = int.tryParse(_reps.text.trim());
    final weight = double.tryParse(_weight.text.trim());
    if (reps == null || reps <= 0) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Enter the number of reps.')));
      return;
    }
    final index = _workingLogged + (_warmup ? 0 : 1);
    final pr = await ref.read(workoutRepositoryProvider).addSet(
          widget.exercise.id,
          reps: reps,
          weightKg: weight,
          isWarmup: _warmup,
          toFailure: _failure && !_warmup,
        );
    if (!mounted) return;
    if (pr) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('New personal record!')));
    }
    if (!_warmup) {
      _prefillFrom(prev, index);
      setState(() => _failure = false);
      widget.onSetLogged();
    }
  }

  /// "+2 vs last time" for a logged working set.
  String? _delta(LoggedSet s, List<PreviousSet> prev, int workingIndex) {
    if (s.isWarmup || workingIndex >= prev.length) return null;
    final was = prev[workingIndex].reps, now = s.reps;
    if (was == null || now == null) return null;
    final d = now - was;
    if (d == 0) return 'same as last time';
    return '${d > 0 ? '+' : '−'}${d.abs()} vs last time';
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(color: AppColors.muted);
    final x = widget.exercise;
    final key = (exerciseId: x.exerciseId, sessionId: widget.sessionId);
    final prev = ref
        .watch(previousSetsProvider(key))
        .maybeWhen(data: (d) => d, orElse: () => const <PreviousSet>[]);
    if (!_prefilled && prev.isNotEmpty) {
      _prefilled = true;
      _prefillFrom(prev, _workingLogged);
    }
    final nextNo = _workingLogged + 1;
    final target = x.planned?.targetForSet(nextNo);

    var working = 0;
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(x.name, style: text.titleSmall),
        if (x.planned != null && x.planned!.target.isNotEmpty)
          Text('Plan: ${x.planned!.target}', style: muted),
        if (prev.isNotEmpty)
          Text('Last time: ${prev.map(_prevText).join(' · ')}', style: muted),
        const SizedBox(height: 8),
        for (final s in x.sets)
          Builder(builder: (_) {
            final delta = _delta(s, prev, s.isWarmup ? 0 : working);
            if (!s.isWarmup) working++;
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(children: [
                SizedBox(width: 56, child: Text(s.isWarmup ? 'Warm-up' : 'Set ${s.setNo}', style: muted)),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(s.text),
                    if (delta != null) Text(delta, style: muted),
                  ]),
                ),
                if (s.isPr) const Icon(Icons.emoji_events_outlined, size: 18, color: AppColors.warning),
                IconButton(
                  tooltip: 'Remove set',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () => ref.read(workoutRepositoryProvider).removeSet(s.id),
                ),
              ]),
            );
          }),
        const SizedBox(height: 8),
        Text(
            _warmup
                ? 'Warm-up set'
                : 'Set $nextNo${target == null ? '' : ' · target $target'}'
                    '${nextNo <= prev.length ? ' · last time ${_prevText(prev[nextNo - 1])}' : ''}',
            style: muted),
        const SizedBox(height: 6),
        Row(children: [
          Expanded(child: _field(_weight, 'kg')),
          const SizedBox(width: 8),
          Expanded(child: _field(_reps, 'reps', digitsOnly: true)),
          const SizedBox(width: 8),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(72, 52)),
            onPressed: () => _addSet(prev),
            child: const Text('Add'),
          ),
        ]),
        Wrap(spacing: 8, children: [
          FilterChip(
            label: const Text('Warm-up set'),
            selected: _warmup,
            onSelected: (v) => setState(() => _warmup = v),
          ),
          FilterChip(
            label: const Text('To failure (F)'),
            selected: _failure,
            onSelected: (v) => setState(() => _failure = v),
          ),
        ]),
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
