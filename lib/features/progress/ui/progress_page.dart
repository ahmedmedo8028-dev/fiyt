import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/date_format.dart';
import '../../../shared/widgets/app_card.dart';
import '../../../shared/widgets/charts.dart';
import '../data/progress_repository.dart';
import '../domain/progress_math.dart';
import '../domain/progress_providers.dart';

class ProgressPage extends ConsumerStatefulWidget {
  const ProgressPage({super.key});

  @override
  ConsumerState<ProgressPage> createState() => _ProgressPageState();
}

class _ProgressPageState extends ConsumerState<ProgressPage> {
  int? _rangeDays = 90; // null = all time

  Future<void> _logWeight(double? last) async {
    final c = TextEditingController(text: last == null ? '' : '$last');
    final kg = await showDialog<double>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Log weight'),
        content: TextField(
          controller: c,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
          decoration: const InputDecoration(labelText: 'Weight today (kg)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () => Navigator.pop(d, double.tryParse(c.text)),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    c.dispose();
    if (kg == null || kg <= 0 || kg > 500) return;
    await ref.read(weightRepositoryProvider).log(kg);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(color: AppColors.muted);
    final all = ref.watch(weightsProvider).maybeWhen(data: (w) => w, orElse: () => const <WeightPoint>[]);
    final now = DateTime.now();
    final shown = _rangeDays == null
        ? all
        : all.where((p) => p.day.isAfter(now.subtract(Duration(days: _rangeDays!)))).toList();
    final weeks = weeklyAverages(all);
    final trend = weightTrend(weeks);
    final note = trend == null ? null : paceNote(trend);
    final last = all.isEmpty ? null : all.last;

    return Scaffold(
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(20), children: [
          Text('Progress', style: text.headlineSmall),
          const SizedBox(height: 16),
          // ---------------------------------------------------------- weight
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Body weight', style: muted),
                    Text(last == null ? '—' : '${last.kg.toStringAsFixed(1)} kg',
                        style: text.headlineSmall),
                  ]),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 40), padding: const EdgeInsets.symmetric(horizontal: 16)),
                  onPressed: () => _logWeight(last?.kg),
                  child: const Text('Log weight'),
                ),
              ]),
              const SizedBox(height: 8),
              Wrap(spacing: 8, children: [
                for (final (label, days) in const [('30 days', 30), ('90 days', 90), ('All', null)])
                  ChoiceChip(
                    label: Text(label),
                    selected: _rangeDays == days,
                    onSelected: (_) => setState(() => _rangeDays = days),
                  ),
              ]),
              const SizedBox(height: 12),
              if (shown.length < 2)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Text('Log your weight on at least two days to see the trend.',
                      style: muted),
                )
              else
                LineChart(points: [for (final p in shown) ChartPoint(p.day, p.kg)]),
              if (trend != null) ...[
                const SizedBox(height: 8),
                Text(
                    'Trend ${signed(trend.kgPerWeek)} kg per week '
                    '(${signed(trend.pctPerWeek)}% of body weight)',
                    style: text.bodyMedium),
                if (note != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(note, style: text.bodySmall?.copyWith(color: AppColors.warning)),
                  ),
              ],
            ]),
          ),
          if (weeks.isNotEmpty) ...[
            const SizedBox(height: 16),
            AppCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Weekly average', style: text.titleSmall),
                Text('Daily weight moves with water and food. Weekly averages show the real change.',
                    style: muted),
                const SizedBox(height: 8),
                for (var i = weeks.length - 1; i >= 0 && i >= weeks.length - 5; i--)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(children: [
                      Expanded(child: Text('Week of ${shortDate(weeks[i].weekStart)}')),
                      Text('${weeks[i].avgKg.toStringAsFixed(1)} kg',
                          style: text.titleSmall),
                      SizedBox(
                        width: 64,
                        child: Text(
                            i == 0 ? '' : signed(weeks[i].avgKg - weeks[i - 1].avgKg),
                            textAlign: TextAlign.right,
                            style: muted),
                      ),
                    ]),
                  ),
              ]),
            ),
          ],
          if (all.isNotEmpty) ...[
            const SizedBox(height: 16),
            AppCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Recent weigh-ins', style: text.titleSmall),
                for (final p in all.reversed.take(5))
                  Row(children: [
                    Expanded(child: Text(dayLabel(p.day))),
                    Text('${p.kg.toStringAsFixed(1)} kg'),
                    IconButton(
                      tooltip: 'Delete',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () => ref.read(weightRepositoryProvider).delete(p.day),
                    ),
                  ]),
              ]),
            ),
          ],
          const SizedBox(height: 16),
          _caloriesCard(text, muted),
          const SizedBox(height: 16),
          _trainingCard(text, muted),
        ]),
      ),
    );
  }

  Widget _caloriesCard(TextTheme text, TextStyle? muted) {
    final days = ref.watch(caloriesProvider).maybeWhen(data: (d) => d, orElse: () => const <DayCalories>[]);
    final goal = ref.watch(calorieGoalProvider).maybeWhen(data: (g) => g, orElse: () => null);
    final logged = days.where((d) => d.kcal > 0).toList();
    final avg = logged.isEmpty
        ? 0
        : (logged.fold<double>(0, (s, d) => s + d.kcal) / logged.length).round();
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Calories, last 14 days', style: text.titleSmall),
        const SizedBox(height: 12),
        if (days.isNotEmpty)
          BarChart(
            values: [for (final d in days) d.kcal],
            labels: [for (final d in days) '${d.day.day}'],
            goal: goal?.toDouble(),
          ),
        const SizedBox(height: 8),
        Text(
            logged.isEmpty
                ? 'Nothing logged yet.'
                : 'Average $avg kcal on ${logged.length} logged days'
                    '${goal == null ? '' : ' · goal $goal'}',
            style: muted),
      ]),
    );
  }

  Widget _trainingCard(TextTheme text, TextStyle? muted) {
    final t = ref.watch(trainingProvider).maybeWhen(data: (t) => t, orElse: () => null);
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Training, last 30 days', style: text.titleSmall),
        const SizedBox(height: 8),
        if (t == null || t.sessions == 0)
          Text('No workouts logged yet.', style: muted)
        else ...[
          Text('${t.sessions} workouts · ${t.sets} working sets'),
          if (t.records.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text('Personal records', style: muted),
            for (final r in t.records)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(children: [
                  const Icon(Icons.emoji_events_outlined, size: 18, color: AppColors.warning),
                  const SizedBox(width: 8),
                  Expanded(
                      child: Text(
                          '${r.exercise} · ${r.weightKg == r.weightKg.roundToDouble() ? r.weightKg.round() : r.weightKg} kg × ${r.reps}')),
                ]),
              ),
          ],
        ],
      ]),
    );
  }
}
