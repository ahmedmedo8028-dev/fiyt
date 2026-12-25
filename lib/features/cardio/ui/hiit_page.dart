import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_card.dart';
import '../domain/cardio_models.dart';
import '../domain/cardio_providers.dart';
import '../domain/hiit_timer.dart';

String _mmss(int s) => '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';

enum _Stage { setup, running, done }

/// Interval timer: set work / rest / rounds, run it, then save the session.
class HiitPage extends ConsumerStatefulWidget {
  const HiitPage({super.key});

  @override
  ConsumerState<HiitPage> createState() => _HiitPageState();
}

class _HiitPageState extends ConsumerState<HiitPage> {
  final _work = TextEditingController(text: '20');
  final _rest = TextEditingController(text: '10');
  final _rounds = TextEditingController(text: '8');
  String _name = 'Tabata';

  _Stage _stage = _Stage.setup;
  List<HiitPhase> _phases = const [];
  Timer? _ticker;
  int _elapsed = 0;
  bool _paused = false;
  bool _saved = false;

  @override
  void dispose() {
    _ticker?.cancel();
    _work.dispose();
    _rest.dispose();
    _rounds.dispose();
    super.dispose();
  }

  void _apply(String name, int work, int rest, int rounds) => setState(() {
        _name = name;
        _work.text = '$work';
        _rest.text = '$rest';
        _rounds.text = '$rounds';
      });

  int get _workSec => int.tryParse(_work.text) ?? 0;
  int get _restSec => int.tryParse(_rest.text) ?? 0;
  int get _roundCount => int.tryParse(_rounds.text) ?? 0;

  bool get _valid => _workSec >= 1 && _restSec >= 0 && _roundCount >= 1 && _roundCount <= 99;

  int get _totalSec => _valid
      ? hiitTotalSeconds(
          buildHiitPhases(workSec: _workSec, restSec: _restSec, rounds: _roundCount))
      : 0;

  void _start() {
    if (!_valid) return;
    _phases = buildHiitPhases(workSec: _workSec, restSec: _restSec, rounds: _roundCount);
    _elapsed = 0;
    _paused = false;
    _saved = false;
    setState(() => _stage = _Stage.running);
    HapticFeedback.mediumImpact();
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _paused) return;
      final before = hiitProgressAt(_phases, _elapsed)?.index;
      setState(() => _elapsed++);
      final after = hiitProgressAt(_phases, _elapsed);
      if (after == null) {
        _ticker?.cancel();
        HapticFeedback.heavyImpact();
        setState(() => _stage = _Stage.done);
      } else if (after.index != before) {
        HapticFeedback.heavyImpact();
      }
    });
  }

  void _end() {
    _ticker?.cancel();
    setState(() => _stage = _Stage.done);
  }

  Future<void> _save() async {
    final rounds = hiitCompletedRounds(_phases, _elapsed);
    final seconds = _elapsed - (_phases.isNotEmpty && _phases.first.kind == HiitPhaseKind.prepare
        ? _phases.first.seconds
        : 0);
    if (seconds < 1) {
      _discard();
      return;
    }
    await ref.read(cardioRepositoryProvider).logHiit(
          name: _name.isEmpty ? 'HIIT' : _name,
          durationSec: seconds,
          rounds: rounds,
        );
    if (!mounted) return;
    setState(() => _saved = true);
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Session saved')));
    context.pop();
  }

  void _discard() => setState(() {
        _stage = _Stage.setup;
        _elapsed = 0;
      });

  Future<void> _savePreset() async {
    final c = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Save protocol'),
        content: TextField(controller: c, autofocus: true, decoration: const InputDecoration(labelText: 'Name')),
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
    if (name == null || name.trim().isEmpty || !_valid) return;
    await ref.read(cardioRepositoryProvider).saveProtocol(
        name: name, workSec: _workSec, restSec: _restSec, rounds: _roundCount);
    if (mounted) setState(() => _name = name.trim());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('HIIT timer'),
        backgroundColor: AppColors.background,
        surfaceTintColor: Colors.transparent,
      ),
      body: SafeArea(
        child: switch (_stage) {
          _Stage.setup => _setup(context),
          _Stage.running => _running(context),
          _Stage.done => _done(context),
        },
      ),
    );
  }

  Widget _field(String label, TextEditingController c) => Expanded(
        child: TextField(
          controller: c,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(labelText: label),
          onChanged: (_) => setState(() {}),
        ),
      );

  Widget _setup(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(color: AppColors.muted);
    final saved = ref.watch(hiitProtocolsProvider)
        .maybeWhen(data: (p) => p, orElse: () => const <SavedProtocol>[]);
    return ListView(padding: const EdgeInsets.all(20), children: [
      Text('Presets', style: text.titleSmall),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 4, children: [
        for (final p in hiitPresets)
          ActionChip(
            label: Text(p.name),
            onPressed: () => _apply(p.name, p.workSec, p.restSec, p.rounds),
          ),
        for (final p in saved)
          InputChip(
            label: Text(p.name),
            onPressed: () => _apply(p.name, p.workSec, p.restSec, p.rounds),
            onDeleted: () => ref.read(cardioRepositoryProvider).deleteProtocol(p.id),
          ),
      ]),
      const SizedBox(height: 16),
      Row(children: [
        _field('Work (s)', _work),
        const SizedBox(width: 12),
        _field('Rest (s)', _rest),
        const SizedBox(width: 12),
        _field('Rounds', _rounds),
      ]),
      const SizedBox(height: 12),
      Text(
          _valid
              ? 'Total ${_mmss(_totalSec)} including a 5 s get-ready'
              : 'Work at least 1 s, rounds 1 to 99',
          style: muted),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton(
            onPressed: _valid ? _savePreset : null, child: const Text('Save as preset')),
      ),
      const SizedBox(height: 8),
      FilledButton(onPressed: _valid ? _start : null, child: const Text('Start')),
    ]);
  }

  Widget _running(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final muted = text.bodyMedium?.copyWith(color: AppColors.muted);
    final p = hiitProgressAt(_phases, _elapsed);
    if (p == null) return const SizedBox.shrink();
    final phase = p.phase;
    final label = switch (phase.kind) {
      HiitPhaseKind.prepare => 'Get ready',
      HiitPhaseKind.work => 'Work',
      HiitPhaseKind.rest => 'Rest',
    };
    final color = switch (phase.kind) {
      HiitPhaseKind.prepare => AppColors.muted,
      HiitPhaseKind.work => AppColors.accentText,
      HiitPhaseKind.rest => AppColors.warning,
    };
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(children: [
        const Spacer(),
        Text(label, style: text.headlineMedium?.copyWith(color: color)),
        Text('${p.remaining}', style: text.displayLarge?.copyWith(fontSize: 120)),
        Text(
            phase.round == 0 ? 'Starting soon' : 'Round ${phase.round} of $_roundCount',
            style: muted),
        const SizedBox(height: 8),
        Text('Elapsed ${_mmss(_elapsed)} of ${_mmss(hiitTotalSeconds(_phases))}', style: muted),
        const Spacer(),
        Row(children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () => setState(() => _paused = !_paused),
              child: Text(_paused ? 'Resume' : 'Pause'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(child: FilledButton(onPressed: _end, child: const Text('End'))),
        ]),
      ]),
    );
  }

  Widget _done(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final rounds = hiitCompletedRounds(_phases, _elapsed);
    final prepare = _phases.isNotEmpty && _phases.first.kind == HiitPhaseKind.prepare
        ? _phases.first.seconds
        : 0;
    final worked = (_elapsed - prepare).clamp(0, 1 << 30).toInt();
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(rounds >= _roundCount ? 'Done!' : 'Session ended', style: text.headlineMedium),
        const SizedBox(height: 12),
        AppCard(
          child: Row(children: [
            Expanded(
                child: Column(children: [
              Text('$rounds', style: text.headlineSmall),
              Text('rounds', style: text.bodySmall?.copyWith(color: AppColors.muted)),
            ])),
            Expanded(
                child: Column(children: [
              Text(_mmss(worked), style: text.headlineSmall),
              Text('time', style: text.bodySmall?.copyWith(color: AppColors.muted)),
            ])),
          ]),
        ),
        const Spacer(),
        FilledButton(onPressed: _saved ? null : _save, child: const Text('Save session')),
        const SizedBox(height: 8),
        OutlinedButton(onPressed: _discard, child: const Text('Discard')),
      ]),
    );
  }
}
