import 'package:drift/native.dart';
import 'package:fitness_app/core/db/database.dart';
import 'package:fitness_app/core/seed/catalog_seeder.dart';
import 'package:fitness_app/features/workout/data/workout_repository.dart';
import 'package:fitness_app/features/workout/domain/workout_models.dart';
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

  // ------------------------------------------------------------ choose days / hybrid week

  Future<String> dayOf(String splitStartsWith, String label) async =>
      (await repo.splitDays(await splitId(splitStartsWith))).firstWhere((d) => d.label == label).id;

  test('a split can be laid on the weekdays you choose', () async {
    final sid = await splitId('Upper');
    final days = await repo.splitDays(sid);
    final upper = days.firstWhere((d) => d.label == 'Upper').id;
    final lower = days.firstWhere((d) => d.label == 'Lower').id;

    await repo.applyWeek({2: upper, 4: lower, 6: upper, 7: lower});
    final week = (await repo.watchWeek().first)!;
    expect(week.splitName, 'Upper / Lower'); // all days from one split
    expect(week.dayFor(1)!.isRest, isTrue);
    expect([for (final d in week.days) d.isRest ? '-' : d.label], ['-', 'Upper', '-', 'Lower', '-', 'Upper', 'Lower']);
    expect(await db.select(db.planDays).get(), hasLength(7));
  });

  test('a hybrid week mixes days from several splits', () async {
    final ant = await dayOf('Anterior', 'Anterior');
    final post = await dayOf('Anterior', 'Posterior');
    final upper = await dayOf('Upper', 'Upper');
    final lower = await dayOf('Upper', 'Lower');
    final full = await dayOf('Full Body', 'Full Body');

    await repo.applyWeek({1: ant, 2: post, 3: upper, 4: lower, 5: full});
    final week = (await repo.watchWeek().first)!;
    expect(week.splitName, isNull); // a custom / hybrid week
    expect([for (final d in week.days) d.label], ['Anterior', 'Posterior', 'Upper', 'Lower', 'Full Body', 'Rest', 'Rest']);
    expect(week.days.where((d) => !d.isRest), hasLength(5));

    // the same split day can be used twice (two Anterior days)
    await repo.applyWeek({1: ant, 2: post, 3: ant, 4: post, 5: full});
    expect((await repo.watchWeek().first)!.dayFor(3)!.label, 'Anterior');
    final choices = await repo.currentWeekChoices();
    expect(choices[1], ant);
    expect(choices[5], full);
    expect(choices[6], isNull);
  });

  test('re-applying keeps exercises on unchanged days and clears changed days', () async {
    final upper = await dayOf('Upper', 'Upper');
    final lower = await dayOf('Upper', 'Lower');
    await repo.applyWeek({1: upper, 2: lower});
    final week = (await repo.watchWeek().first)!;
    await repo.addExerciseToDay(week.dayFor(1)!.id, await exerciseId('Flat Barbell Bench Press'));
    await repo.addExerciseToDay(week.dayFor(2)!.id, await exerciseId('Back Squat'));

    await repo.applyWeek({1: upper, 2: upper}); // Monday unchanged, Tuesday changed
    final after = (await repo.watchWeek().first)!;
    expect(after.dayFor(1)!.id, week.dayFor(1)!.id);
    expect(after.dayFor(1)!.exerciseCount, 1);
    expect(after.dayFor(2)!.exerciseCount, 0);
  });

  test('a week needs a training day, valid weekdays and known split days', () async {
    expect(() => repo.applyWeek({1: null, 2: null}), throwsArgumentError);
    expect(() => repo.applyWeek({}), throwsArgumentError);
    final upper = await dayOf('Upper', 'Upper');
    expect(() => repo.applyWeek({8: upper}), throwsArgumentError);
    expect(() => repo.applyWeek({1: 'does-not-exist'}), throwsArgumentError);
  });

  test('Hybrid Athlete presets mix lifting with endurance and sport days', () async {
    await repo.applySplit(await splitId('Hybrid Athlete (Strength + Endurance)'));
    var week = (await repo.watchWeek().first)!;
    expect(week.dayFor(1)!.label, 'Lower Strength');
    expect(week.dayFor(2)!.label, 'Intervals / Tempo Run');
    expect(week.dayFor(2)!.isRest, isFalse);
    expect(week.dayFor(2)!.muscleGroupIds, isEmpty); // endurance day, logged in Cardio
    expect(week.dayFor(7)!.isRest, isTrue);

    await repo.applySplit(await splitId('Hybrid Athlete (Strength + Combat)'));
    week = (await repo.watchWeek().first)!;
    expect(week.days.map((d) => d.label), contains('Jiu-Jitsu / Grappling'));
  });

  // ------------------------------------------------------------ failure and per-set reps

  test('max reps can be failure, or every set can have its own rep target', () async {
    await repo.applyWeek({1: await dayOf('Push', 'Push')});
    final dayId = (await repo.watchWeek().first)!.dayFor(1)!.id;
    await repo.addExerciseToDay(dayId, await exerciseId('Cable Fly'));
    var x = (await repo.watchDayExercises(dayId).first).single;

    await repo.updateTarget(x.id, sets: 3, repMin: 8, toFailure: true);
    x = (await repo.watchDayExercises(dayId).first).single;
    expect(x.toFailure, isTrue);
    expect(x.repMax, isNull);
    expect(x.target, '3 × 8–F');
    expect(x.targetForSet(2), '8–F');

    await repo.updateTarget(x.id, sets: 4, repMin: 1, setTargets: ['12', '10', '8', 'failure']);
    x = (await repo.watchDayExercises(dayId).first).single;
    expect(x.setTargets, ['12', '10', '8', 'F']);
    expect(x.target, '4 × 12 / 10 / 8 / F');
    expect(x.targetForSet(1), '12');
    expect(x.targetForSet(4), 'F');
    expect(x.toFailure, isFalse);

    // back to a plain range
    await repo.updateTarget(x.id, sets: 3, repMin: 8, repMax: 12);
    x = (await repo.watchDayExercises(dayId).first).single;
    expect(x.setTargets, isEmpty);
    expect(x.target, '3 × 8–12');

    expect(() => repo.updateTarget(x.id, sets: 3, repMin: 8), throwsArgumentError); // no max, no failure
    expect(() => repo.updateTarget(x.id, sets: 3, repMin: 1, setTargets: ['10', '8']), throwsArgumentError);
    expect(() => repo.updateTarget(x.id, sets: 2, repMin: 1, setTargets: ['10', 'x']), throwsArgumentError);
    expect(normalizeSetTarget('فشل'), 'F');
    expect(normalizeSetTarget(' f '), 'F');
    expect(normalizeSetTarget('0'), isNull);
  });

  test('sets can be taken to failure and compare with the same set last time', () async {
    final bench = await exerciseId('Flat Barbell Bench Press');
    await repo.applyWeek({1: await dayOf('Push', 'Push')});
    final dayId = (await repo.watchWeek().first)!.dayFor(1)!.id;
    await repo.addExerciseToDay(dayId, bench);
    final x = (await repo.watchDayExercises(dayId).first).single;
    await repo.updateTarget(x.id, sets: 3, repMin: 1, setTargets: ['12', '10', 'F']);

    final week1 = await repo.startSession(day: monday, planDayId: dayId);
    var se = (await repo.watchSession(week1).first)!.exercises.single;
    expect(se.planned!.target, '3 × 12 / 10 / F'); // the plan travels with the workout
    await repo.addSet(se.id, reps: 12, weightKg: 60);
    await repo.addSet(se.id, reps: 20, weightKg: 20, isWarmup: true);
    await repo.addSet(se.id, reps: 9, weightKg: 60);
    await repo.addSet(se.id, reps: 7, weightKg: 60, toFailure: true);
    se = (await repo.watchSession(week1).first)!.exercises.single;
    expect(se.sets.last.toFailure, isTrue);
    expect(se.sets.last.text, '60 kg × 7 (failure)');

    // nothing earlier yet
    expect(await repo.previousSets(bench, excludeSessionId: week1), isEmpty);

    final week2 = await repo.startSession(day: DateTime(2026, 12, 7), planDayId: dayId);
    final prev = await repo.previousSets(bench, excludeSessionId: week2);
    expect(prev.map((p) => p.reps), [12, 9, 7]); // working sets only, warm-up left out
    expect(prev.map((p) => p.toFailure), [false, false, true]);
    expect(prev.first.weightKg, 60);
  });

  test('the Shrugs filter finds only shrug exercises', () async {
    final names = [for (final e in await repo.searchExercises('', shrugsOnly: true)) e.name];
    expect(names, containsAll(['Barbell Shrug', 'Dumbbell Shrug', 'Cable Shrug']));
    expect(names.every((n) => n.toLowerCase().contains('shrug')), isTrue);
  });

  test('abs, core and forearms exercises exist to be offered on any day', () async {
    for (final group in ['Abs', 'Core', 'Forearms']) {
      final id = (await repo.muscleGroups()).firstWhere((g) => g.name == group).id;
      expect(await repo.searchExercises('', muscleGroupId: id), isNotEmpty, reason: group);
    }
  });

  test('splits are listed in the chosen order, without the old Hybrid preset', () async {
    final names = [for (final s in await repo.splits()) s.name];
    expect(names.take(6).toList(), [
      'Push / Pull / Legs (PPL)',
      'Upper / Lower',
      'Anterior / Posterior',
      'Body Part ("Bro") Split',
      'Full Body',
      'Arnold Split',
    ]);
    expect(names.skip(6).every((n) => n.startsWith('Hybrid Athlete')), isTrue);
    expect(names, isNot(contains('Hybrid')));
  });
}
