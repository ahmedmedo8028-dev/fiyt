import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/database.dart';
import '../../../core/providers.dart';
import 'workout_models.dart';

final weekPlanProvider = StreamProvider.autoDispose<WeekPlan?>(
    (ref) => ref.watch(workoutRepositoryProvider).watchWeek());

final dayExercisesProvider = StreamProvider.autoDispose.family<List<DayExercise>, String>(
    (ref, planDayId) => ref.watch(workoutRepositoryProvider).watchDayExercises(planDayId));

final splitsProvider = FutureProvider.autoDispose<List<WorkoutSplit>>(
    (ref) => ref.watch(workoutRepositoryProvider).splits());

final splitDaysProvider = FutureProvider.autoDispose.family<List<SplitDay>, String>(
    (ref, splitId) => ref.watch(workoutRepositoryProvider).splitDays(splitId));

final muscleGroupsProvider = FutureProvider.autoDispose<List<MuscleGroup>>(
    (ref) => ref.watch(workoutRepositoryProvider).muscleGroups());

final sessionProvider = StreamProvider.autoDispose.family<SessionView?, String>(
    (ref, sessionId) => ref.watch(workoutRepositoryProvider).watchSession(sessionId));

typedef ExerciseQuery = ({String query, String? groupId});

final exerciseSearchProvider =
    FutureProvider.autoDispose.family<List<ExerciseListItem>, ExerciseQuery>(
        (ref, q) => ref
            .watch(workoutRepositoryProvider)
            .searchExercises(q.query, muscleGroupId: q.groupId));
