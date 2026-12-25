import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'db/database.dart';
import 'seed/catalog_seeder.dart';
import '../features/cardio/data/cardio_repository.dart';
import '../features/food/data/food_catalog_repository.dart';
import '../features/food/data/food_diary_repository.dart';
import '../features/food/data/water_repository.dart';
import '../features/home/data/home_repository.dart';
import '../features/progress/data/progress_repository.dart';
import '../features/progress/data/weight_repository.dart';
import '../features/steps/data/steps_repository.dart';
import '../features/settings/data/profile_repository.dart';
import '../features/workout/data/workout_repository.dart';

final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

/// Replace with the signed-in Supabase user id once the login screen exists.
final userIdProvider = Provider<String>((ref) => 'local-dev-user');

/// Called after local writes; main.dart overrides it with SyncScheduler.requestSoon.
final syncRequestProvider = Provider<void Function()>((ref) => () {});

final foodDiaryRepositoryProvider = Provider((ref) => FoodDiaryRepository(
    ref.watch(databaseProvider), ref.watch(userIdProvider),
    onChanged: ref.watch(syncRequestProvider)));

final foodCatalogRepositoryProvider = Provider((ref) => FoodCatalogRepository(
    ref.watch(databaseProvider), ref.watch(userIdProvider),
    onChanged: ref.watch(syncRequestProvider)));

final waterRepositoryProvider = Provider((ref) => WaterRepository(
    ref.watch(databaseProvider), ref.watch(userIdProvider),
    onChanged: ref.watch(syncRequestProvider)));

final weightRepositoryProvider = Provider((ref) => WeightRepository(
    ref.watch(databaseProvider), ref.watch(userIdProvider),
    onChanged: ref.watch(syncRequestProvider)));

final profileRepositoryProvider = Provider((ref) => ProfileRepository(
    ref.watch(databaseProvider), ref.watch(userIdProvider),
    onChanged: ref.watch(syncRequestProvider)));

final workoutRepositoryProvider = Provider((ref) => WorkoutRepository(
    ref.watch(databaseProvider), ref.watch(userIdProvider),
    onChanged: ref.watch(syncRequestProvider)));

final cardioRepositoryProvider = Provider((ref) => CardioRepository(
    ref.watch(databaseProvider), ref.watch(userIdProvider),
    onChanged: ref.watch(syncRequestProvider)));

final stepsRepositoryProvider = Provider((ref) => StepsRepository(
    ref.watch(databaseProvider), ref.watch(userIdProvider),
    onChanged: ref.watch(syncRequestProvider)));

final progressRepositoryProvider = Provider(
    (ref) => ProgressRepository(ref.watch(databaseProvider), ref.watch(userIdProvider)));

final homeRepositoryProvider =
    Provider((ref) => HomeRepository(ref.watch(databaseProvider)));

/// True once the user finished onboarding on this device.
final profileExistsProvider = FutureProvider<bool>(
    (ref) => ref.watch(profileRepositoryProvider).exists());

/// Loads the starter catalog (foods, exercises, splits) once per install.
final catalogSeedProvider = FutureProvider<void>(
    (ref) => CatalogSeeder(ref.watch(databaseProvider)).seedIfNeeded());
