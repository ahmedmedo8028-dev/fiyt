import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_card.dart';
import '../../../shared/widgets/charts.dart';
import '../domain/steps_providers.dart';

String _thousands(int n) => n.toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');

const _dayLetters = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

class StepsPage extends ConsumerWidget {
  const StepsPage({super.key});

  Future<void> _setTotal(BuildContext context, WidgetRef ref, int current) async {
    final c = TextEditingController(text: current == 0 ? '' : '$current');
    final value = await showDialog<int>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text("Today's steps"),
        content: TextField(
          controller: c,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(labelText: 'Total steps today'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () => Navigator.pop(d, int.tryParse(c.text)),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    c.dispose();
    if (value == null) return;
    try {
      await ref.read(stepsRepositoryProvider).setSteps(DateTime.now(), value);
    } on ArgumentError catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${e.message}')));
      }
    }
  }

  /// Change the daily goal. It applies from today; earlier days keep the goal they had.
  Future<void> _editGoal(BuildContext context, WidgetRef ref, int? current, int average) async {
    final suggested = average > 0 ? (((average * 1.1) / 500).round() * 500).clamp(1000, 40000).toInt() : null;
    final c = TextEditingController(text: current == null ? '' : '$current');
    final value = await showDialog<int>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, setState) => AlertDialog(
          title: const Text('Daily steps goal'),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            TextField(
              controller: c,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(labelText: 'Steps per day'),
            ),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final g in const [5000, 7500, 10000, 12500, 15000])
                ActionChip(label: Text(_thousands(g)), onPressed: () => setState(() => c.text = '$g')),
            ]),
            if (suggested != null) ...[
              const SizedBox(height: 12),
              ActionChip(
                avatar: const Icon(Icons.auto_graph, size: 18),
                label: Text('Suggested: ${_thousands(suggested)} (your average + 10%)'),
                onPressed: () => setState(() => c.text = '$suggested'),
              ),
            ],
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
              onPressed: () => Navigator.pop(d, int.tryParse(c.text)),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    c.dispose();
    if (value == null || value < 500 || value > 100000 || value == current) return;
    await ref.read(profileRepositoryProvider).saveTargets(steps: value);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(color: AppColors.muted);
    final week = ref.watch(stepsWeekProvider);
    final goal = ref.watch(stepsGoalProvider).maybeWhen(data: (g) => g, orElse: () => null);
    return Scaffold(
      body: SafeArea(
        child: week.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('Could not load steps: $e')),
          data: (w) {
            final today = w.days.last.steps;
            final progress = goal == null || goal == 0 ? 0.0 : (today / goal).clamp(0.0, 1.0);
            return ListView(padding: const EdgeInsets.all(20), children: [
              Text('Steps', style: text.headlineSmall),
              const SizedBox(height: 16),
              AppCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Today', style: muted),
                  Text(_thousands(today), style: text.displaySmall),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 10,
                      backgroundColor: AppColors.border,
                      color: AppColors.accent,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(children: [
                    Expanded(
                      child: Text(
                          goal == null
                              ? 'No daily goal set'
                              : today >= goal
                                  ? 'Goal of ${_thousands(goal)} reached'
                                  : '${_thousands(goal - today)} to reach ${_thousands(goal)}',
                          style: muted),
                    ),
                    TextButton.icon(
                      onPressed: () => _editGoal(context, ref, goal, w.average),
                      icon: const Icon(Icons.edit_outlined, size: 16),
                      label: Text(goal == null ? 'Set goal' : 'Change goal'),
                    ),
                  ]),
                  const SizedBox(height: 12),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final n in const [500, 1000, 2000])
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
                        onPressed: () =>
                            ref.read(stepsRepositoryProvider).addSteps(DateTime.now(), n),
                        child: Text('+${_thousands(n)}'),
                      ),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
                      onPressed: () => _setTotal(context, ref, today),
                      child: const Text('Set total'),
                    ),
                  ]),
                ]),
              ),
              const SizedBox(height: 16),
              AppCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Last 7 days', style: text.titleSmall),
                  const SizedBox(height: 12),
                  BarChart(
                    values: [for (final d in w.days) d.steps.toDouble()],
                    labels: [for (final d in w.days) _dayLetters[d.day.weekday - 1]],
                    goal: goal?.toDouble(),
                  ),
                  const SizedBox(height: 8),
                  Text(
                      w.average == 0
                          ? 'No steps logged yet this week.'
                          : 'Average ${_thousands(w.average)} per day'
                              '${goal == null ? '' : ' · goal reached on ${w.goalDays} of 7 days'}',
                      style: muted),
                ]),
              ),
              const SizedBox(height: 16),
              AppCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Apple Health and Health Connect', style: text.titleSmall),
                  const SizedBox(height: 4),
                  Text(
                      'Automatic syncing needs the phone app. This web preview '
                      'cannot read your health data, so enter steps by hand here.',
                      style: muted),
                  const SizedBox(height: 10),
                  const OutlinedButton(onPressed: null, child: Text('Connect (phone app only)')),
                ]),
              ),
            ]);
          },
        ),
      ),
    );
  }
}
