import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers.dart';
import 'steps_source.dart';

final stepsGoalProvider = StreamProvider.autoDispose<int?>(
    (ref) => ref.watch(profileRepositoryProvider).watchStepsGoal(DateTime.now()));

final stepsWeekProvider = StreamProvider.autoDispose<StepsWeek>((ref) async* {
  final goal = await ref.watch(stepsGoalProvider.future);
  yield* ref.watch(stepsRepositoryProvider).watchWeek(goal: goal);
});
