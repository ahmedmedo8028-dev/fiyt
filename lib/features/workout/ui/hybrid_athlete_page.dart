import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/db/database.dart';
import '../../../core/theme/app_theme.dart';
import '../data/workout_repository.dart';
import '../domain/workout_models.dart';
import '../domain/workout_providers.dart';
import 'split_picker_page.dart';

enum _Kind { strength, endurance, rest }

_Kind _kindOf(SplitDay d) {
  if (d.isRest) return _Kind.rest;
  return d.label.contains('Strength') ? _Kind.strength : _Kind.endurance;
}

/// Hybrid Athlete presets: a week that mixes lifting with endurance and sport days.
class HybridAthletePage extends ConsumerWidget {
  const HybridAthletePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(color: AppColors.muted);
    final splits = ref.watch(splitsProvider).maybeWhen(
        data: (all) => [for (final s in all) if (WorkoutRepository.isHybridAthlete(s)) s],
        orElse: () => const <WorkoutSplit>[]);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Hybrid Athlete'),
        backgroundColor: AppColors.background,
        surfaceTintColor: Colors.transparent,
      ),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(20), children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                  colors: [AppColors.prussian, Color(0xFF123A57)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Icon(Icons.bolt, color: AppColors.warning),
                const SizedBox(width: 8),
                Text('Train like a hybrid athlete', style: text.titleMedium),
              ]),
              const SizedBox(height: 8),
              Text(
                  'Strength work for muscle and power, plus endurance and sport in the '
                  'same week: running, swimming, Hyrox, CrossFit, calisthenics, '
                  'kickboxing, MMA or jiu-jitsu. Pick a week, then move the days to '
                  'fit your schedule.',
                  style: text.bodySmall?.copyWith(color: AppColors.text)),
              const SizedBox(height: 10),
              Wrap(spacing: 16, children: [
                _legend(Icons.fitness_center, 'Strength', AppColors.accentText, text),
                _legend(Icons.directions_run, 'Endurance / sport', AppColors.warning, text),
                _legend(Icons.hotel, 'Rest', AppColors.muted, text),
              ]),
            ]),
          ),
          const SizedBox(height: 16),
          for (final s in splits) ...[
            _HybridCard(split: s),
            const SizedBox(height: 12),
          ],
          Text(
              'Endurance and sport days are logged in the Cardio tab. Want a different '
              'mix? Build your own week from any splits.',
              style: muted),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => context.push('/workout/week'),
            child: const Text('Build a hybrid week'),
          ),
        ]),
      ),
    );
  }

  static Widget _legend(IconData icon, String label, Color color, TextTheme text) =>
      Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 4),
        Text(label, style: text.bodySmall?.copyWith(color: AppColors.text)),
      ]);
}

class _HybridCard extends ConsumerWidget {
  const _HybridCard({required this.split});

  final WorkoutSplit split;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(color: AppColors.muted);
    final days = ref.watch(splitDaysProvider(split.id)).maybeWhen(
        data: (d) => d, orElse: () => const <SplitDay>[]);
    final name = split.name.replaceFirst('Hybrid Athlete ', '');
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => SplitPickerPage.choose(context, ref, split),
      child: Ink(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          border: Border.all(color: AppColors.prussian, width: 1.5),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(name.replaceAll(RegExp(r'[()]'), ''), style: text.titleMedium)),
            const Icon(Icons.chevron_right, color: AppColors.accentText),
          ]),
          Text(SplitPickerPage.daysText(split),
              style: text.bodySmall?.copyWith(color: AppColors.accentText)),
          if (split.description != null) ...[
            const SizedBox(height: 4),
            Text(split.description!, style: muted),
          ],
          const SizedBox(height: 10),
          for (final d in days)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(children: [
                SizedBox(
                  width: 40,
                  child: Text(weekdayNames[(d.dayIndex - 1).clamp(0, 6)].substring(0, 3),
                      style: muted),
                ),
                Icon(
                  switch (_kindOf(d)) {
                    _Kind.strength => Icons.fitness_center,
                    _Kind.endurance => Icons.directions_run,
                    _Kind.rest => Icons.hotel,
                  },
                  size: 16,
                  color: switch (_kindOf(d)) {
                    _Kind.strength => AppColors.accentText,
                    _Kind.endurance => AppColors.warning,
                    _Kind.rest => AppColors.muted,
                  },
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(d.label,
                      style: text.bodyMedium?.copyWith(
                          color: d.isRest ? AppColors.muted : AppColors.text)),
                ),
              ]),
            ),
        ]),
      ),
    );
  }
}
