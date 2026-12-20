import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:fitness_app/core/db/database.dart';
import 'package:fitness_app/core/seed/catalog_seeder.dart';
import 'package:fitness_app/core/seed/seed_data.dart';
import 'package:fitness_app/features/food/data/food_catalog_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase.forTesting(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<int> count(TableInfo table) async =>
      (await db.customSelect('SELECT COUNT(*) AS n FROM ${table.actualTableName}').getSingle())
          .read<int>('n');

  test('seed ids are unique and every exercise has a primary muscle', () {
    final ids = [
      ...seedFoods.map((f) => f.id),
      ...seedExercises.map((e) => e.id),
      ...seedMuscleHeads.map((h) => h.id),
      ...seedSplits.map((s) => s.id),
      ...seedSplits.expand((s) => s.days.map((d) => d.id)),
    ];
    expect(ids.toSet().length, ids.length);
    expect(seedExercises.every((e) => e.primary.isNotEmpty), isTrue);
    expect(seedSplits.every((s) => s.days.length == 7), isTrue);
  });

  test('seeding fills the catalog once and never marks rows dirty', () async {
    final seeder = CatalogSeeder(db);
    await seeder.seedIfNeeded();
    await seeder.seedIfNeeded(); // second run does nothing

    expect(await count(db.foods), seedFoods.length);
    expect(await count(db.exercises), seedExercises.length);
    expect(await count(db.muscleHeads), seedMuscleHeads.length);
    expect(await count(db.workoutSplits), seedSplits.length);
    expect(await count(db.splitDays), seedSplits.length * 7);

    final dirty = await db.customSelect(
        'SELECT (SELECT COUNT(*) FROM foods WHERE dirty = 1) + '
        '(SELECT COUNT(*) FROM exercises WHERE dirty = 1) AS n').getSingle();
    expect(dirty.read<int>('n'), 0);
  });

  test('food search finds natural foods by plural, by several words and ignores case', () async {
    await CatalogSeeder(db).seedIfNeeded();
    final foods = FoodCatalogRepository(db, 'u1');

    Future<List<String>> names(String q) async =>
        [for (final f in await foods.search(q)) f.name];

    expect(await names('eggs'), contains('Egg (whole, 1 large)'));
    expect(await names('tomatoes'), contains('Tomato'));
    expect(await names('CHICKEN breast'), contains('Chicken breast (cooked)'));
    expect(await names('rice'), contains('White rice (cooked)'));
    expect(await names('rice white'), ['White rice (cooked)']);
    expect(await names('qqqq'), isEmpty);
    expect((await foods.search('')).length, seedFoods.length);
  });

  test('food search also understands Arabic names and spelling variants', () async {
    await CatalogSeeder(db).seedIfNeeded();
    final foods = FoodCatalogRepository(db, 'u1');

    Future<List<String>> names(String q) async =>
        [for (final f in await foods.search(q)) f.name];

    expect(await names('بيض'), contains('Egg (whole, 1 large)'));
    expect(await names('بيضه'), contains('Egg (whole, 1 large)')); // ta marbuta typed as ha
    expect(await names('رز أبيض'), ['White rice (cooked)']);
    expect(await names('ارز'), contains('Rice (uncooked)'));
    expect(await names('كشري'), ['Koshari']);
    expect(await names('فراخ'), contains('Chicken breast (cooked)'));
    expect(seedFoodArabic.length, seedFoods.length);
  });

  test('custom foods are private to their owner', () async {
    await CatalogSeeder(db).seedIfNeeded();
    await FoodCatalogRepository(db, 'u1').create(name: 'My Egg Dish', calories: 200);
    final mine = await FoodCatalogRepository(db, 'u1').search('my egg');
    final theirs = await FoodCatalogRepository(db, 'u2').search('my egg');
    expect(mine.map((f) => f.name), ['My Egg Dish']);
    expect(theirs, isEmpty);
  });
}
