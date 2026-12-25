import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers.dart';
import '../data/progress_repository.dart';
import 'progress_math.dart';

final weightsProvider = StreamProvider.autoDispose<List<WeightPoint>>(
    (ref) => ref.watch(progressRepositoryProvider).watchWeights());

final caloriesProvider = StreamProvider.autoDispose<List<DayCalories>>(
    (ref) => ref.watch(progressRepositoryProvider).watchCalories(days: 14));

final calorieGoalProvider = StreamProvider.autoDispose<int?>(
    (ref) => ref.watch(profileRepositoryProvider).watchCalorieGoal(DateTime.now()));

final trainingProvider = StreamProvider.autoDispose<TrainingSummary>(
    (ref) => ref.watch(progressRepositoryProvider).watchTraining(days: 30));
