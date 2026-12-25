import 'package:drift/native.dart';
import 'package:fitness_app/core/db/database.dart';
import 'package:fitness_app/features/food/data/food_diary_repository.dart';
import 'package:fitness_app/features/progress/data/progress_repository.dart';
import 'package:fitness_app/features/progress/data/weight_repository.dart';
import 'package:fitness_app/features/progress/domain/progress_math.dart';
import 'package:fitness_app/features/steps/data/steps_repository.dart';
import 'package:fitness_app/features/steps/domain/steps_source.dart';
import 'package:fitness_app/features/workout/data/workout_repository.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeHealth implements StepsSource {
  _FakeHealth(this.data);
  final Map<int, int> data; // days ago -> steps
  final today = DateTime(2026, 12, 25);

  @override
  String get name => 'health';

  @override
  Future<int?> stepsFor(DateTime day) async =>
      data[DateTime(today.year, today.month, today.day).difference(day).inDays];
}

void main() {
  group('progress math', () {
    test('weekly averages group by Monday and trend uses the last two weeks', () {
      final pts = [
        WeightPoint(DateTime(2026, 12, 7), 81.0), // Monday
        WeightPoint(DateTime(2026, 12, 9), 80.0),
        WeightPoint(DateTime(2026, 12, 14), 80.0), // next Monday
        WeightPoint(DateTime(2026, 12, 16), 79.0),
      ];
      final weeks = weeklyAverages(pts);
      expect(weeks.map((w) => w.weekStart), [DateTime(2026, 12, 7), DateTime(2026, 12, 14)]);
      expect(weeks.map((w) => w.avgKg), [80.5, 79.5]);

      final t = weightTrend(weeks)!;
      expect(t.kgPerWeek, closeTo(-1.0, 1e-9));
      expect(t.pctPerWeek, closeTo(-1.0 / 80.5 * 100, 1e-9));
      expect(weightTrend(weeks.take(1).toList()), isNull);
    });

    test('mondayOf and pace notes', () {
      expect(mondayOf(DateTime(2026, 12, 13)), DateTime(2026, 12, 7)); // Sunday
      expect(mondayOf(DateTime(2026, 12, 7)), DateTime(2026, 12, 7));
      expect(paceNote(const WeightTrend(-0.4, -0.5)), isNull);
      expect(paceNote(const WeightTrend(-1.0, -1.2)), contains('losing faster'));
      expect(paceNote(const WeightTrend(0.9, 1.1)), contains('gaining faster'));
      expect(signed(-0.44), '−0.4');
      expect(signed(0.44), '+0.4');
      expect(signed(0.0), '0.0');
    });
  });

  group('steps', () {
    late AppDatabase db;
    late StepsRepository repo;
    final today = DateTime(2026, 12, 25);

    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      repo = StepsRepository(db, 'u1');
    });
    tearDown(() => db.close());

    test('set, add and replace keep one row per day', () async {
      await repo.setSteps(today, 3000);
      expect(await repo.addSteps(today, 1000), 4000);
      await repo.setSteps(today, 4500);
      expect(await repo.stepsFor(today), 4500);
      expect(await db.select(db.dailySteps).get(), hasLength(1));
      expect(() => repo.setSteps(today, -1), throwsArgumentError);
      expect(await repo.addSteps(today, -999999), 0); // never below zero
    });

    test('week view fills empty days and counts goal days', () async {
      await repo.setSteps(today, 10000);
      await repo.setSteps(today.subtract(const Duration(days: 1)), 6000);
      await repo.setSteps(today.subtract(const Duration(days: 8)), 9999); // outside the week
      final w = await repo.watchWeek(goal: 8000, today: today).first;
      expect(w.days, hasLength(7));
      expect(w.days.last.steps, 10000);
      expect(w.days.first.steps, 0);
      expect(w.average, 8000);
      expect(w.goalDays, 1);
      expect((await repo.watchWeek(goal: null, today: today).first).goalDays, 0);
    });

    test('importing from a health source', () async {
      await repo.setSteps(today, 2000); // manual
      await repo.setSteps(today.subtract(const Duration(days: 1)), 9000, source: 'health');
      final health = _FakeHealth({0: 7000, 1: 5000, 2: 4000});
      final n = await repo.importFrom(health, today: today);
      expect(n, 2); // today overwrites manual, yesterday keeps the higher health number
      expect(await repo.stepsFor(today), 7000);
      expect(await repo.stepsFor(today.subtract(const Duration(days: 1))), 9000);
      expect(await repo.stepsFor(today.subtract(const Duration(days: 2))), 4000);
    });
  });

  group('progress queries', () {
    late AppDatabase db;
    final today = DateTime(2026, 12, 25);

    setUp(() => db = AppDatabase.forTesting(NativeDatabase.memory()));
    tearDown(() => db.close());

    test('weights are ordered, one per day, and can be deleted', () async {
      final w = WeightRepository(db, 'u1');
      final read = ProgressRepository(db, 'u1');
      await w.log(81, day: DateTime(2026, 12, 20));
      await w.log(80, day: DateTime(2026, 12, 18));
      await w.log(80.4, day: DateTime(2026, 12, 20)); // same day replaces

      var pts = await read.watchWeights().first;
      expect(pts.map((p) => p.kg), [80.0, 80.4]);
      await w.delete(DateTime(2026, 12, 18));
      pts = await read.watchWeights().first;
      expect(pts.map((p) => p.kg), [80.4]);
      await w.log(79.5, day: DateTime(2026, 12, 18)); // deleted day can be logged again
      expect((await read.watchWeights().first).map((p) => p.kg), [79.5, 80.4]);
    });

    test('calories per day over a fixed window', () async {
      final food = FoodDiaryRepository(db, 'u1');
      await food.addQuick(day: today, slotNo: 1, calories: 500);
      await food.addQuick(day: today, slotNo: 2, calories: 700);
      await food.addQuick(day: today.subtract(const Duration(days: 2)), slotNo: 1, calories: 900);
      await food.addQuick(day: today.subtract(const Duration(days: 20)), slotNo: 1, calories: 111);

      final days = await ProgressRepository(db, 'u1').watchCalories(days: 14, today: today).first;
      expect(days, hasLength(14));
      expect(days.last.kcal, 1200);
      expect(days[days.length - 3].kcal, 900);
      expect(days.fold<double>(0, (s, d) => s + d.kcal), 2100);
    });

    test('training summary counts workouts with sets and lists records', () async {
      final workouts = WorkoutRepository(db, 'u1');
      final empty = await workouts.startSession(day: today, name: 'Empty'); // no sets: not counted
      expect(empty, isNotEmpty);

      await db.into(db.exercises).insert(ExercisesCompanion.insert(id: 'e1', name: 'Bench'));
      final id = await workouts.startSession(day: DateTime(2026, 12, 24), name: 'Chest');
      await workouts.addExerciseToSession(id, 'e1');
      final se = (await workouts.watchSession(id).first)!.exercises.single.id;
      await workouts.addSet(se, reps: 5, weightKg: 100);
      await workouts.addSet(se, reps: 5, weightKg: 105); // PR
      await workouts.addSet(se, reps: 10, weightKg: 40, isWarmup: true);

      final t = await ProgressRepository(db, 'u1').watchTraining(days: 30, today: today).first;
      expect(t.sessions, 1);
      expect(t.sets, 2);
      expect(t.records.single.exercise, 'Bench');
      expect(t.records.single.weightKg, 105);
      expect(t.records.single.reps, 5);
    });
  });
}
