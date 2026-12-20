import 'package:drift/native.dart';
import 'package:fitness_app/core/calc/calc.dart';
import 'package:fitness_app/core/db/database.dart';
import 'package:fitness_app/features/food/data/food_diary_repository.dart';
import 'package:fitness_app/features/settings/data/profile_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late FoodDiaryRepository food;
  late ProfileRepository profile;
  final day = DateTime(2026, 11, 30);

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    food = FoodDiaryRepository(db, 'u1');
    profile = ProfileRepository(db, 'u1');
  });

  tearDown(() => db.close());

  test('meals: 1 to 8 only, blank names get a default', () async {
    expect(food.saveMealSlots([]), throwsArgumentError);
    expect(food.saveMealSlots(List.filled(9, 'x')), throwsArgumentError);

    await food.saveMealSlots(['Breakfast', '  ', 'Dinner']);
    final slots = await food.watchMealSlots().first;
    expect(slots.map((s) => s.name), ['Breakfast', 'Meal 2', 'Dinner']);
  });

  test('fewer meals moves logged food into the last meal and keeps totals', () async {
    await food.saveMealSlots(['A', 'B', 'C', 'D', 'E', 'F']);
    await food.addQuick(day: day, slotNo: 5, calories: 300);
    await food.addQuick(day: day, slotNo: 6, calories: 200);
    await food.addQuick(day: day, slotNo: 1, calories: 100);

    await food.saveMealSlots(['A', 'B', 'C']);
    expect((await food.watchMealSlots().first).map((s) => s.name), ['A', 'B', 'C']);

    final entries = await food.watchDay(day).first;
    expect(entries.map((e) => e.slotNo), [1, 3, 3]);
    expect(entries.fold<double>(0, (a, e) => a + e.calories), 600);
    expect(entries.where((e) => e.slotNo == 3).every((e) => e.dirty), isTrue);

    // growing again brings the hidden meals back with their new names
    await food.saveMealSlots(['A', 'B', 'C', 'D', 'E']);
    expect((await food.watchMealSlots().first).map((s) => s.name), ['A', 'B', 'C', 'D', 'E']);
  });

  test('profile can be read back and targets are looked up per goal and date', () async {
    expect(await profile.getProfile(), isNull);

    final energy = computeEnergyProfile(
      heightCm: 180,
      weightKg: 80,
      birthDate: DateTime(1998, 6, 1),
      sex: Sex.male,
      activity: ActivityLevel.moderate,
      on: day,
    );
    await profile.saveProfile(
      heightCm: 180,
      weightKg: 80,
      birthDate: DateTime(1998, 6, 1),
      sex: Sex.male,
      activity: ActivityLevel.moderate,
      goal: Goal.cut,
      energy: energy,
    );
    final p = (await profile.getProfile())!;
    expect(p.goal, 'cut');
    expect(p.sex, 'male');
    expect(p.activityLevel, 'moderate');
    expect(p.tdeeKcal, energy.tdeeKcal);

    await profile.saveTargets(calories: 2000, from: DateTime(2026, 11, 1));
    await profile.saveTargets(waterMl: 3000, from: DateTime(2026, 11, 5));
    await profile.saveTargets(calories: 1900, from: DateTime(2026, 11, 20));

    final now = await profile.currentTargets(day);
    expect(now.calories, 1900);
    expect(now.waterMl, 3000);
    expect(now.steps, isNull);

    final early = await profile.currentTargets(DateTime(2026, 11, 3));
    expect(early.calories, 2000);
    expect(early.waterMl, isNull);
  });
}
