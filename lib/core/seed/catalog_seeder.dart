import 'dart:convert';

import 'package:drift/drift.dart';

import '../db/database.dart';
import 'seed_data.dart';

/// Puts the starter catalog (natural foods, muscles, splits, exercises) into the
/// local database once, so the app is useful offline and before any server exists.
///
/// Ids match fitness_seed.sql, so rows pulled from Supabase later update these
/// rows instead of duplicating them. Seeded rows are not dirty: they never push.
class CatalogSeeder {
  CatalogSeeder(this._db);

  final AppDatabase _db;

  /// Bump when seed_data.dart gains rows; the new rows are added on next start.
  static const marker = 'seed:catalog:3';

  Future<void> seedIfNeeded() async {
    final done = await (_db.select(_db.syncState)
          ..where((s) => s.entity.equals(marker)))
        .getSingleOrNull();
    if (done != null) return;

    await _db.transaction(() async {
      await _db.batch((b) {
        const ignore = InsertMode.insertOrIgnore;
        b.insertAll(
            _db.foods,
            [
              for (final f in seedFoods)
                FoodsCompanion.insert(
                  id: f.id,
                  name: f.name,
                  servingG: Value(f.servingG),
                  calories: f.calories,
                  proteinG: Value(f.proteinG),
                  carbsG: Value(f.carbsG),
                  fatG: Value(f.fatG),
                ),
            ],
            mode: ignore);
        b.insertAll(_db.sports,
            [for (final s in seedSports) SportsCompanion.insert(id: s.id, name: s.name)],
            mode: ignore);
        b.insertAll(
            _db.muscleGroups,
            [for (final g in seedMuscleGroups) MuscleGroupsCompanion.insert(id: g.id, name: g.name)],
            mode: ignore);
        b.insertAll(
            _db.muscleHeads,
            [
              for (final h in seedMuscleHeads)
                MuscleHeadsCompanion.insert(id: h.id, muscleGroupId: h.groupId, name: h.name),
            ],
            mode: ignore);
        b.insertAll(
            _db.exercises,
            [
              for (final e in seedExercises)
                ExercisesCompanion.insert(
                  id: e.id,
                  name: e.name,
                  sportId: Value(e.sportId),
                  equipment: Value(e.equipment),
                ),
            ],
            mode: ignore);
        b.insertAll(
            _db.exerciseMuscles,
            [
              for (final e in seedExercises) ...[
                for (final h in e.primary)
                  ExerciseMusclesCompanion.insert(
                      exerciseId: e.id, muscleHeadId: h, role: const Value('primary')),
                for (final h in e.secondary)
                  ExerciseMusclesCompanion.insert(
                      exerciseId: e.id, muscleHeadId: h, role: const Value('secondary')),
              ],
            ],
            mode: ignore);
        b.insertAll(
            _db.workoutSplits,
            [
              for (final s in seedSplits)
                WorkoutSplitsCompanion.insert(
                  id: s.id,
                  name: s.name,
                  daysPerWeekMin: s.daysMin,
                  daysPerWeekMax: s.daysMax,
                  description: Value(s.description),
                ),
            ],
            mode: ignore);
        b.insertAll(
            _db.splitDays,
            [
              for (final s in seedSplits)
                for (final d in s.days)
                  SplitDaysCompanion.insert(
                    id: d.id,
                    splitId: s.id,
                    dayIndex: d.dayIndex,
                    label: d.label,
                    isRest: Value(d.isRest),
                    muscleGroupIds: Value(jsonEncode(d.groupIds)),
                  ),
            ],
            mode: ignore);
      });
      await _db.into(_db.syncState).insertOnConflictUpdate(
          SyncStateCompanion.insert(entity: marker, lastPulledAt: Value(DateTime.now().toUtc())));
    });
  }
}
