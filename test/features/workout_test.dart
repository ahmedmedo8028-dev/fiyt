import 'package:drift/native.dart';
import 'package:fitness_app/core/db/database.dart';
import 'package:fitness_app/core/seed/catalog_seeder.dart';
import 'package:fitness_app/features/workout/data/workout_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late WorkoutRepository repo;
  late int changes;
  final monday = DateTime(2026, 11, 30);
  final tuesday = DateTime(2026, 12, 1);

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    await CatalogSeeder(db).seedIfNeeded();
    changes = 0;
    repo = WorkoutRepository(db, 'u1', onChanged: () => changes++);
  });

  tearDown(() => db.close());

  Future<String> splitId(String startsWith) async =>
      (await repo.splits()).firstWhere((s) => s.name.startsWith(startsWith)).id;

  Future<String> exerciseId(String name) async =>
      (await repo.searchExercises(name)).firstWhere((e) => e.name == name).id;

  test('applying a split creates a 7-day week with rest days', () async {
    await repo.applySplit(await splitId('Push'));
    final week = (await repo.watchWeek().first)!;
    expect(week.splitName, 'Push / Pull / Legs (PPL)');
    expect(week.days.map((d) => d.weekday), [1, 2, 3, 4, 5, 6, 7]);
    expect(week.dayFor(1)!.label, 'Push');
    expect(week.dayFor(1)!.muscleGroupIds, hasLength(3));
    expect(week.dayFor(7)!.isRest, isTrue);
    expect(changes, 1);
    final plan = await db.select(db.userPlans).getSingle();
    expect(plan.dirty, isTrue);
  });

  test('changing the split reuses the same plan and days and clears exercises', () async {
    await repo.applySplit(await splitId('Push'));
    final mondayId = (await repo.watchWeek().first)!.dayFor(1)!.id;
    expect(await repo.addExerciseToDay(mondayId, await exerciseId('Flat Barbell Bench Press')), isTrue);

    await repo.applySplit(await splitId('Upper'));
    final week = (await repo.watchWeek().first)!;
    expect(week.splitName, 'Upper / Lower');
    expect(week.dayFor(1)!.id, mondayId); // same row, updated in place
    expect(week.dayFor(1)!.label, 'Upper');
    expect(week.dayFor(1)!.exerciseCount, 0);
    expect(await db.select(db.userPlans).get(), hasLength(1));
    expect(await db.select(db.planDays).get(), hasLength(7));
  });

  test('a day can be renamed and set to rest; empty names are rejected', () async {
    await repo.applySplit(await splitId('Full Body'));
    final id = (await repo.watchWeek().first)!.dayFor(2)!.id; // a rest day
    await repo.updateDay(id, label: 'Cardio only', isRest: false);
    final day = (await repo.watchWeek().first)!.dayFor(2)!;
    expect(day.label, 'Cardio only');
    expect(day.isRest, isFalse);
    expect(repo.updateDay(id, label: '  '), throwsArgumentError);
  });

  test('plan day exercises: add, no duplicates, edit target, remove', () async {
    await repo.applySplit(await splitId('Push'));
    final dayId = (await repo.watchWeek().first)!.dayFor(1)!.id;
    final bench = await exerciseId('Flat Barbell Bench Press');
    final fly = await exerciseId('Cable Fly');

    expect(await repo.addExerciseToDay(dayId, bench), isTrue);
    expect(await repo.addExerciseToDay(dayId, bench), isFalse);
    expect(await repo.addExerciseToDay(dayId, fly, sets: 4, repMin: 10, repMax: 15), isTrue);

    var list = await repo.watchDayExercises(dayId).first;
    expect(list.map((x) => x.name), ['Flat Barbell Bench Press', 'Cable Fly']);
    expect(list.first.target, '3 × 8–12');
    expect(list.last.target, '4 × 10–15');

    await repo.updateTarget(list.first.id, sets: 5, repMin: 5, repMax: 5);
    list = await repo.watchDayExercises(dayId).first;
    expect(list.first.target, '5 × 5');
    expect(repo.updateTarget(list.first.id, sets: 3, repMin: 10, repMax: 8), throwsArgumentError);

    await repo.removeDayExercise(list.first.id);
    list = await repo.watchDayExercises(dayId).first;
    expect(list.map((x) => x.name), ['Cable Fly']);
    expect((await repo.watchWeek().first)!.dayFor(1)!.exerciseCount, 1);
  });

  test('exercise search filters by muscle group and needs every word', () async {
    final chest = (await repo.muscleGroups()).firstWhere((g) => g.name == 'Chest').id;
    final chestNames = [for (final e in await repo.searchExercises('', muscleGroupId: chest)) e.name];
    expect(chestNames, contains('Flat Barbell Bench Press'));
    expect(chestNames, isNot(contains('Back Squat')));

    final incline = [for (final e in await repo.searchExercises('incline press')) e.name];
    expect(incline, containsAll(['Incline Dumbbell Press', 'Incline Barbell Press']));
    expect(incline, isNot(contains('Incline Dumbbell Curl')));

    final item = (await repo.searchExercises('Incline Dumbbell Press')).single;
    expect(item.subtitle, 'Dumbbell · Upper Chest');
  });

  test('starting a workout copies the plan day and resuming returns the same session', () async {
    await repo.applySplit(await splitId('Push'));
    final dayId = (await repo.watchWeek().first)!.dayFor(1)!.id;
    await repo.addExerciseToDay(dayId, await exerciseId('Flat Barbell Bench Press'));
    await repo.addExerciseToDay(dayId, await exerciseId('Lateral Raise'));

    final id = await repo.startSession(day: monday, planDayId: dayId);
    expect(await repo.startSession(day: monday, planDayId: dayId), id);

    final session = (await repo.watchSession(id).first)!;
    expect(session.name, 'Push');
    expect(session.exercises.map((x) => x.name), ['Flat Barbell Bench Press', 'Lateral Raise']);
    expect(session.exercises.every((x) => x.sets.isEmpty), isTrue);
  });

  test('a free workout starts empty and exercises can be added once', () async {
    final id = await repo.startSession(day: monday, name: 'Workout');
    final squat = await exerciseId('Back Squat');
    expect(await repo.addExerciseToSession(id, squat), isTrue);
    expect(await repo.addExerciseToSession(id, squat), isFalse);
    expect((await repo.watchSession(id).first)!.exercises, hasLength(1));
  });

  test('sets: numbering, warm-ups, removal and personal records', () async {
    final bench = await exerciseId('Flat Barbell Bench Press');
    final s1 = await repo.startSession(day: monday, name: 'Chest');
    await repo.addExerciseToSession(s1, bench);
    final se1 = (await repo.watchSession(s1).first)!.exercises.single.id;

    expect(await repo.addSet(se1, reps: 5, weightKg: 100), isFalse); // first time ever: no PR
    expect(await repo.addSet(se1, reps: 5, weightKg: 105), isTrue);
    expect(await repo.addSet(se1, reps: 5, weightKg: 105), isFalse); // equal is not a record
    expect(await repo.addSet(se1, reps: 10, weightKg: 200, isWarmup: true), isFalse);
    expect(await repo.addSet(se1, reps: 8), isFalse); // bodyweight, no weight

    var sets = (await repo.watchSession(s1).first)!.exercises.single.sets;
    expect(sets.map((s) => s.setNo), [1, 2, 3, 4, 5]);
    expect(sets[1].isPr, isTrue);
    expect(sets[1].text, '105 kg × 5');
    expect(sets[4].text, 'BW × 8');

    await repo.removeSet(sets.last.id);
    sets = (await repo.watchSession(s1).first)!.exercises.single.sets;
    expect(sets, hasLength(4));

    expect(repo.addSet(se1, reps: -1), throwsArgumentError);

    // next week: beating 105 is a record again, 90 is not
    final s2 = await repo.startSession(day: DateTime(2026, 12, 7), name: 'Chest');
    await repo.addExerciseToSession(s2, bench);
    final se2 = (await repo.watchSession(s2).first)!.exercises.single.id;
    expect(await repo.addSet(se2, reps: 4, weightKg: 110), isTrue);
    expect(await repo.addSet(se2, reps: 8, weightKg: 90), isFalse);
  });

  test('last set comes from the most recent other session', () async {
    final bench = await exerciseId('Flat Barbell Bench Press');
    final s1 = await repo.startSession(day: monday, name: 'A');
    await repo.addExerciseToSession(s1, bench);
    final se1 = (await repo.watchSession(s1).first)!.exercises.single.id;
    await repo.addSet(se1, reps: 8, weightKg: 80);
    await repo.addSet(se1, reps: 5, weightKg: 90);
    await repo.addSet(se1, reps: 12, weightKg: 40, isWarmup: true);

    final s2 = await repo.startSession(day: tuesday, name: 'B');
    expect(await repo.lastSet(bench, excludeSessionId: s2), (weightKg: 90.0, reps: 5));
    expect(await repo.lastSet(bench, excludeSessionId: s1), isNull);
  });

  test('finishing a workout stores its duration and marks it for sync', () async {
    final id = await repo.startSession(day: monday, name: 'A');
    await repo.finishSession(id, durationMin: 52);
    final row = await db.select(db.workoutSessions).getSingle();
    expect(row.durationMin, 52);
    expect(row.dirty, isTrue);
  });
}
