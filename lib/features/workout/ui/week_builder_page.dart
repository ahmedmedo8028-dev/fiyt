import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/db/database.dart';
import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/app_card.dart';
import '../domain/workout_models.dart';
import '../domain/workout_providers.dart';

/// Choose what you train on each weekday. Start from one split (its days are placed on
/// the week and you can move them), or build a hybrid week by taking days from
/// several splits, e.g. two Anterior/Posterior days, an Upper day, a Lower day and a
/// Full Body day.
class WeekBuilderPage extends ConsumerStatefulWidget {
  const WeekBuilderPage({super.key, this.splitId});

  final String? splitId; // start from this split; null = your current week or empty

  @override
  ConsumerState<WeekBuilderPage> createState() => _WeekBuilderPageState();
}

class _WeekBuilderPageState extends ConsumerState<WeekBuilderPage> {
  Map<int, String?>? _choice; // weekday -> split day id (null = rest)
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final repo = ref.read(workoutRepositoryProvider);
    Map<int, String?> start;
    // Coming from a split's "Choose my training days" starts blank: you decide every
    // day. Editing the week (no split given) starts from your current plan.
    start = widget.splitId != null ? const {} : await repo.currentWeekChoices();
    if (!mounted) return;
    setState(() => _choice = {for (var w = 1; w <= 7; w++) w: start[w]});
  }

  int get _trainingDays => (_choice ?? const {}).values.where((v) => v != null).length;

  Future<void> _pick(int weekday, Map<WorkoutSplit, List<SplitDay>> catalog) async {
    final current = _choice![weekday];
    SplitDay? currentDay;
    for (final days in catalog.values) {
      for (final d in days) {
        if (d.id == current) currentDay = d;
      }
    }
    final picked = await showModalBottomSheet<_Pick>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _DaySheet(
        title: weekdayNames[weekday - 1],
        catalog: catalog,
        selected: currentDay,
        firstSplitId: widget.splitId,
      ),
    );
    if (picked == null || !mounted) return;
    setState(() => _choice = {..._choice!, weekday: picked.dayId});
  }

  Future<void> _apply() async {
    final repo = ref.read(workoutRepositoryProvider);
    final hasPlan = await repo.watchWeek().first != null;
    if (!mounted) return;
    if (hasPlan) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Update your week?'),
          content: const Text(
              'Days you change lose the exercises you added to them. Days you leave '
              'as they are keep their exercises. Logged workouts are never removed.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Update'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    setState(() => _saving = true);
    try {
      await repo.applyWeek(_choice!);
      if (mounted) context.go('/workout');
    } on ArgumentError catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${e.message}')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(color: AppColors.muted);
    final catalog = ref.watch(trainingDaysBySplitProvider).maybeWhen(
        data: (c) => c, orElse: () => const <WorkoutSplit, List<SplitDay>>{});
    final byId = {
      for (final days in catalog.values)
        for (final d in days) d.id: d,
    };
    final choice = _choice;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Your training week'),
        backgroundColor: AppColors.background,
        surfaceTintColor: Colors.transparent,
      ),
      body: SafeArea(
        child: choice == null
            ? const Center(child: CircularProgressIndicator())
            : Column(children: [
                Expanded(
                  child: ListView(padding: const EdgeInsets.all(20), children: [
                    Text(
                        'Tap a weekday to choose what you train. Take days from one split '
                        'or mix several (a hybrid week).',
                        style: muted),
                    const SizedBox(height: 12),
                    for (var w = 1; w <= 7; w++) ...[
                      AppCard(
                        onTap: () => _pick(w, catalog),
                        child: Row(children: [
                          SizedBox(
                            width: 96,
                            child: Text(weekdayNames[w - 1],
                                style: text.bodyMedium?.copyWith(color: AppColors.muted)),
                          ),
                          Expanded(
                            child: Text(
                                choice[w] == null ? 'Rest' : (byId[choice[w]]?.label ?? '…'),
                                style: text.titleSmall?.copyWith(
                                    color: choice[w] == null ? AppColors.muted : AppColors.text)),
                          ),
                          const Icon(Icons.expand_more, color: AppColors.accentText),
                        ]),
                      ),
                      const SizedBox(height: 8),
                    ],
                  ]),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                  child: Row(children: [
                    Expanded(
                        child: Text('$_trainingDays training '
                            '${_trainingDays == 1 ? 'day' : 'days'} per week', style: muted)),
                    const SizedBox(width: 12),
                    FilledButton(
                      style: FilledButton.styleFrom(minimumSize: const Size(140, 48)),
                      onPressed: _trainingDays == 0 || _saving ? null : _apply,
                      child: const Text('Apply week'),
                    ),
                  ]),
                ),
              ]),
      ),
    );
  }
}

class _Pick {
  const _Pick(this.dayId);
  final String? dayId; // null = rest
}

class _DaySheet extends StatelessWidget {
  const _DaySheet({
    required this.title,
    required this.catalog,
    required this.selected,
    required this.firstSplitId,
  });

  final String title;
  final Map<WorkoutSplit, List<SplitDay>> catalog;
  final SplitDay? selected; // matched by name, so repeated days show one check
  final String? firstSplitId; // the split the user started from is listed first

  /// A split repeats its days (Push, Pull, Legs, Push, Pull, Legs): list each once.
  static List<SplitDay> _unique(List<SplitDay> days) {
    final seen = <String>{};
    return [
      for (final d in days)
        if (seen.add('${d.label}|${d.muscleGroupIds}')) d,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final splits = catalog.keys.toList()
      ..sort((a, b) {
        if (a.id == firstSplitId) return -1;
        if (b.id == firstSplitId) return 1;
        return a.name.compareTo(b.name);
      });
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      maxChildSize: 0.95,
      builder: (context, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.all(20),
        children: [
          Text(title, style: text.titleLarge),
          const SizedBox(height: 8),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Rest day'),
            trailing: selected == null
                ? const Icon(Icons.check, color: AppColors.accentText)
                : null,
            onTap: () => Navigator.pop(context, const _Pick(null)),
          ),
          for (final sp in splits) ...[
            const Divider(),
            Text(sp.name, style: text.titleSmall?.copyWith(color: AppColors.accentText)),
            for (final d in _unique(catalog[sp]!))
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(d.label),
                trailing: selected != null &&
                        selected!.splitId == d.splitId &&
                        selected!.label == d.label &&
                        selected!.muscleGroupIds == d.muscleGroupIds
                    ? const Icon(Icons.check, color: AppColors.accentText)
                    : null,
                onTap: () => Navigator.pop(context, _Pick(d.id)),
              ),
          ],
        ],
      ),
    );
  }
}
