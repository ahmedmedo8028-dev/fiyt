import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/db/database.dart';
import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_card.dart';
import '../data/workout_repository.dart';
import '../domain/workout_models.dart';
import '../domain/workout_providers.dart';

/// Choose one of the preset splits (Full Body, Upper/Lower, PPL, Bro, Arnold ...).
class SplitPickerPage extends ConsumerWidget {
  const SplitPickerPage({super.key});

  static String daysText(WorkoutSplit s) => s.daysPerWeekMin == s.daysPerWeekMax
      ? '${s.daysPerWeekMin} days per week'
      : '${s.daysPerWeekMin}–${s.daysPerWeekMax} days per week';

  static Future<void> choose(BuildContext context, WidgetRef ref, WorkoutSplit split) async {
    final use = await showModalBottomSheet<_Use>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _SplitPreview(split: split),
    );
    if (use == null || !context.mounted) return;
    if (use == _Use.chooseDays) {
      context.push('/workout/week?split=${split.id}');
      return;
    }

    final repo = ref.read(workoutRepositoryProvider);
    final hasPlan = await repo.watchWeek().first != null;
    if (!context.mounted) return;
    if (hasPlan) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Replace your current plan?'),
          content: const Text(
              'Your week is replaced by this split. Exercises you added to the '
              'days of your current plan are cleared. Logged workouts are kept.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Replace'),
            ),
          ],
        ),
      );
      if (ok != true || !context.mounted) return;
    }
    await repo.applySplit(split.id);
    if (context.mounted) context.go('/workout');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(color: AppColors.muted);
    final splits = ref.watch(splitsProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Workout split'),
        backgroundColor: AppColors.background,
        surfaceTintColor: Colors.transparent,
      ),
      body: SafeArea(
        child: splits.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('Could not load splits: $e')),
          data: (all) => _body(context, ref, all, text, muted),
        ),
      ),
    );
  }

  Widget _body(BuildContext context, WidgetRef ref, List<WorkoutSplit> all, TextTheme text,
      TextStyle? muted) {
    final list = [for (final s in all) if (!WorkoutRepository.isHybridAthlete(s)) s];
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text('Pick a starting point. You can choose which weekday gets which part '
            'of the split, and edit every day afterwards.',
            style: muted),
        const SizedBox(height: 12),
        for (final s in list) ...[
          AppCard(
            onTap: () => choose(context, ref, s),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(s.name, style: text.titleSmall),
                  Text(daysText(s), style: text.bodySmall?.copyWith(color: AppColors.accentText)),
                  if (s.description != null) Text(s.description!, style: muted),
                ]),
              ),
              const Icon(Icons.chevron_right, color: AppColors.accentText),
            ]),
          ),
          const SizedBox(height: 8),
        ],
        const SizedBox(height: 8),
        // Hybrid Athlete: its own page and look
        InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => context.push('/workout/hybrid'),
          child: Ink(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                  colors: [AppColors.prussian, Color(0xFF123A57)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(children: [
              const Icon(Icons.bolt, size: 32, color: AppColors.warning),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Hybrid Athlete', style: text.titleMedium),
                  Text('Lifting plus running, swimming, Hyrox, CrossFit, calisthenics '
                      'or combat sports in the same week.',
                      style: text.bodySmall?.copyWith(color: AppColors.text)),
                ]),
              ),
              const Icon(Icons.chevron_right),
            ]),
          ),
        ),
        const SizedBox(height: 8),
        AppCard(
          onTap: () => context.push('/workout/week'),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Build a hybrid week', style: text.titleSmall),
                Text('Mix days from different splits',
                    style: text.bodySmall?.copyWith(color: AppColors.accentText)),
                Text('For example two Anterior / Posterior days, an Upper day, '
                    'a Lower day and a Full Body day.',
                    style: muted),
              ]),
            ),
            const Icon(Icons.chevron_right, color: AppColors.accentText),
          ]),
        ),
      ],
    );
  }
}

enum _Use { chooseDays, asLaidOut }

class _SplitPreview extends ConsumerWidget {
  const _SplitPreview({required this.split});

  final WorkoutSplit split;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final days = ref.watch(splitDaysProvider(split.id));
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(split.name, style: text.titleLarge),
        Text(SplitPickerPage.daysText(split),
            style: text.bodySmall?.copyWith(color: AppColors.muted)),
        const SizedBox(height: 12),
        days.when(
          loading: () => const Padding(
              padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())),
          error: (e, _) => Text('Could not load days: $e'),
          data: (rows) => Column(children: [
            for (final d in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(children: [
                  SizedBox(
                    width: 96,
                    child: Text(weekdayNames[(d.dayIndex - 1).clamp(0, 6)],
                        style: text.bodyMedium?.copyWith(color: AppColors.muted)),
                  ),
                  Text(d.label,
                      style: text.bodyMedium
                          ?.copyWith(color: d.isRest ? AppColors.muted : AppColors.text)),
                ]),
              ),
          ]),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () => Navigator.pop(context, _Use.chooseDays),
          child: const Text('Choose my training days'),
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: () => Navigator.pop(context, _Use.asLaidOut),
          child: const Text('Use as laid out above'),
        ),
      ]),
    );
  }
}
