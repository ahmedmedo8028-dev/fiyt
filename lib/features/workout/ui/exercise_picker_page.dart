import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/database.dart';
import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../domain/workout_providers.dart';

/// Search the exercise catalog and add exercises to a plan day or a running workout.
class ExercisePickerPage extends ConsumerStatefulWidget {
  const ExercisePickerPage({super.key, this.dayId, this.sessionId, this.groupIds = const []});

  final String? dayId; // add to this plan day ...
  final String? sessionId; // ... or to this running workout
  final List<String> groupIds; // muscle groups offered as filters (empty = all groups)

  @override
  ConsumerState<ExercisePickerPage> createState() => _ExercisePickerPageState();
}

class _ExercisePickerPageState extends ConsumerState<ExercisePickerPage> {
  String _query = '';
  String? _groupId; // null = All
  bool _shrugs = false; // the Shrugs filter
  final _added = <String>{};

  Future<void> _add(String exerciseId, String name) async {
    final repo = ref.read(workoutRepositoryProvider);
    final added = widget.sessionId != null
        ? await repo.addExerciseToSession(widget.sessionId!, exerciseId)
        : await repo.addExerciseToDay(widget.dayId!, exerciseId);
    if (!mounted) return;
    setState(() => _added.add(exerciseId));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        duration: const Duration(seconds: 2),
        content: Text(added ? 'Added $name' : '$name is already there')));
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(color: AppColors.muted);
    final groups = ref.watch(muscleGroupsProvider).maybeWhen(data: (g) => g, orElse: () => const <MuscleGroup>[]);
    // Abs, Core and Forearms are offered on every day (push, pull ... any day).
    const always = {'Abs', 'Core', 'Forearms'};
    final offered = [
      for (final g in groups)
        if (widget.groupIds.isEmpty ||
            widget.groupIds.contains(g.id) ||
            always.contains(g.name))
          g,
    ];
    final results = ref.watch(
        exerciseSearchProvider((query: _query, groupId: _shrugs ? null : _groupId, shrugs: _shrugs)));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Add exercise'),
        backgroundColor: AppColors.background,
        surfaceTintColor: Colors.transparent,
        actions: [
          TextButton(onPressed: () => Navigator.maybePop(context), child: const Text('Done')),
        ],
      ),
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
            child: TextField(
              decoration: const InputDecoration(
                labelText: 'Search exercises',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: const Text('All'),
                    selected: _groupId == null && !_shrugs,
                    onSelected: (_) => setState(() {
                      _groupId = null;
                      _shrugs = false;
                    }),
                  ),
                ),
                for (final g in offered)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(g.name),
                      selected: _groupId == g.id && !_shrugs,
                      onSelected: (_) => setState(() {
                        _groupId = g.id;
                        _shrugs = false;
                      }),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: const Text('Shrugs'),
                    selected: _shrugs,
                    onSelected: (_) => setState(() {
                      _shrugs = true;
                      _groupId = null;
                    }),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: results.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Search failed: $e')),
              data: (items) => items.isEmpty
                  ? Center(child: Text('No exercises match', style: muted))
                  : ListView(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      children: [
                        for (final x in items)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(x.name),
                            subtitle: Text(x.subtitle, style: muted),
                            trailing: Icon(
                              _added.contains(x.id) ? Icons.check_circle : Icons.add_circle_outline,
                              color: _added.contains(x.id) ? AppColors.accentText : null,
                            ),
                            onTap: () => _add(x.id, x.name),
                          ),
                      ],
                    ),
            ),
          ),
        ]),
      ),
    );
  }
}
