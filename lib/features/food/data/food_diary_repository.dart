import 'package:drift/drift.dart';

import '../../../core/db/database.dart';
import '../../../core/db/stamp.dart';
import '../domain/meal_slot.dart';

class FoodDiaryRepository {
  FoodDiaryRepository(this._db, this._userId, {this.onChanged});

  final AppDatabase _db;
  final String _userId;
  final void Function()? onChanged;

  void _checkSlot(int slot) {
    if (slot < 1 || slot > 8) throw ArgumentError('Meal slot must be between 1 and 8.');
  }

  /// Direct calories (and optional macros): no food name, no brand.
  Future<void> addQuick({
    required DateTime day,
    required int slotNo,
    required double calories,
    double? proteinG,
    double? carbsG,
    double? fatG,
  }) =>
      _insert(
        day: isoDay(day),
        slotNo: slotNo,
        calories: calories,
        proteinG: proteinG,
        carbsG: carbsG,
        fatG: fatG,
        source: 'quick_add',
      );

  /// A food from search / barcode / meal scan. Nutrition values are snapshots.
  Future<void> addFood({
    required DateTime day,
    required int slotNo,
    required String foodId,
    required String label,
    required double quantity,
    required double calories,
    double? proteinG,
    double? carbsG,
    double? fatG,
    required String source, // search | barcode | meal_scan
  }) =>
      _insert(
        day: isoDay(day),
        slotNo: slotNo,
        foodId: foodId,
        label: label,
        quantity: quantity,
        calories: calories,
        proteinG: proteinG,
        carbsG: carbsG,
        fatG: fatG,
        source: source,
      );

  Future<void> _insert({
    required String day,
    required int slotNo,
    String? foodId,
    String? label,
    double quantity = 1,
    required double calories,
    double? proteinG,
    double? carbsG,
    double? fatG,
    required String source,
  }) async {
    _checkSlot(slotNo);
    if (calories < 0) throw ArgumentError('Calories cannot be negative.');
    await _db.into(_db.foodEntries).insert(FoodEntriesCompanion.insert(
          id: newId(),
          userId: _userId,
          loggedOn: day,
          slotNo: slotNo,
          foodId: Value(foodId),
          label: Value(label),
          quantity: Value(quantity),
          calories: calories,
          proteinG: Value(proteinG),
          carbsG: Value(carbsG),
          fatG: Value(fatG),
          source: source,
          updatedAt: Value(nowUtc()),
          dirty: const Value(true),
        ));
    onChanged?.call();
  }

  /// Copies one meal from another day (or another slot) into [toDay]/[toSlot].
  Future<int> copyMeal({
    required DateTime fromDay,
    required int fromSlot,
    required DateTime toDay,
    required int toSlot,
  }) async {
    _checkSlot(fromSlot);
    _checkSlot(toSlot);
    final rows = await _entries(isoDay(fromDay), fromSlot);
    await _db.transaction(() async {
      for (final r in rows) {
        await _copy(r, isoDay(toDay), toSlot);
      }
    });
    if (rows.isNotEmpty) onChanged?.call();
    return rows.length;
  }

  /// Copies every meal of [fromDay] into [toDay], keeping the slots.
  Future<int> copyDay({required DateTime fromDay, required DateTime toDay}) async {
    final rows = await _entries(isoDay(fromDay), null);
    await _db.transaction(() async {
      for (final r in rows) {
        await _copy(r, isoDay(toDay), r.slotNo);
      }
    });
    if (rows.isNotEmpty) onChanged?.call();
    return rows.length;
  }

  Future<void> remove(String id) async {
    final now = nowUtc();
    await (_db.update(_db.foodEntries)..where((e) => e.id.equals(id))).write(
      FoodEntriesCompanion(
        deletedAt: Value(now),
        updatedAt: Value(now),
        dirty: const Value(true),
      ),
    );
    onChanged?.call();
  }

  /// Live diary for one day, ordered by meal slot. Deleted rows are hidden.
  Stream<List<FoodEntry>> watchDay(DateTime day) {
    final d = isoDay(day);
    return (_db.select(_db.foodEntries)
          ..where((e) =>
              e.userId.equals(_userId) & e.loggedOn.equals(d) & e.deletedAt.isNull())
          ..orderBy([(e) => OrderingTerm.asc(e.slotNo)]))
        .watch();
  }

  /// The user's meals (1 to 8). Falls back to the default four until customized.
  Stream<List<MealSlotInfo>> watchMealSlots() => (_db.select(_db.mealSlots)
        ..where((s) => s.userId.equals(_userId) & s.deletedAt.isNull())
        ..orderBy([(s) => OrderingTerm.asc(s.slotNo)]))
      .watch()
      .map((rows) => rows.isEmpty
          ? MealSlotInfo.defaults
          : [for (final r in rows) MealSlotInfo(r.slotNo, r.name)]);

  /// Saves the meal list: [names] are meals 1..n (1 to 8). Meals above n are hidden
  /// and their logged food moves into meal n, so no calories disappear from totals.
  Future<void> saveMealSlots(List<String> names) async {
    if (names.isEmpty || names.length > 8) {
      throw ArgumentError('You can have between 1 and 8 meals.');
    }
    final n = names.length;
    final now = nowUtc();
    await _db.transaction(() async {
      for (var i = 0; i < n; i++) {
        final clean = names[i].trim();
        await _db.into(_db.mealSlots).insertOnConflictUpdate(MealSlotsCompanion.insert(
              userId: _userId,
              slotNo: i + 1,
              name: clean.isEmpty ? 'Meal ${i + 1}' : clean,
              updatedAt: Value(now),
              deletedAt: const Value(null),
              dirty: const Value(true),
            ));
      }
      await (_db.update(_db.mealSlots)
            ..where((s) =>
                s.userId.equals(_userId) &
                s.slotNo.isBiggerThanValue(n) &
                s.deletedAt.isNull()))
          .write(MealSlotsCompanion(
        deletedAt: Value(now),
        updatedAt: Value(now),
        dirty: const Value(true),
      ));
      await (_db.update(_db.foodEntries)
            ..where((e) =>
                e.userId.equals(_userId) &
                e.slotNo.isBiggerThanValue(n) &
                e.deletedAt.isNull()))
          .write(FoodEntriesCompanion(
        slotNo: Value(n),
        updatedAt: Value(now),
        dirty: const Value(true),
      ));
    });
    onChanged?.call();
  }

  Future<List<FoodEntry>> _entries(String day, int? slot) {
    final query = _db.select(_db.foodEntries)
      ..where((e) {
        final base =
            e.userId.equals(_userId) & e.loggedOn.equals(day) & e.deletedAt.isNull();
        return slot == null ? base : base & e.slotNo.equals(slot);
      })
      ..orderBy([(e) => OrderingTerm.asc(e.slotNo)]);
    return query.get();
  }

  Future<void> _copy(FoodEntry r, String toDay, int toSlot) =>
      _db.into(_db.foodEntries).insert(FoodEntriesCompanion.insert(
            id: newId(),
            userId: _userId,
            loggedOn: toDay,
            slotNo: toSlot,
            foodId: Value(r.foodId),
            recipeId: Value(r.recipeId),
            label: Value(r.label),
            quantity: Value(r.quantity),
            calories: r.calories,
            proteinG: Value(r.proteinG),
            carbsG: Value(r.carbsG),
            fatG: Value(r.fatG),
            source: r.source,
            updatedAt: Value(nowUtc()),
            dirty: const Value(true),
          ));
}
