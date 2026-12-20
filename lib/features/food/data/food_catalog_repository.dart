import 'package:drift/drift.dart';

import '../../../core/db/database.dart';
import '../../../core/db/stamp.dart';
import '../../../core/seed/seed_data.dart';

/// Foods you can search: global ones (owner null) plus your own custom foods.
class FoodCatalogRepository {
  FoodCatalogRepository(this._db, this._userId, {this.onChanged});

  final AppDatabase _db;
  final String _userId;
  final void Function()? onChanged;

  /// Every word of [query] must appear in the food name or brand (case-insensitive
  /// for ASCII), and "eggs" also finds "Egg". Empty query lists foods A-Z.
  Future<List<Food>> search(String query, {int limit = 200}) {
    final tokens = query
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList();
    final stmt = _db.select(_db.foods)
      ..where((f) {
        Expression<bool> cond =
            f.deletedAt.isNull() & (f.ownerId.isNull() | f.ownerId.equals(_userId));
        for (final token in tokens) {
          Expression<bool>? any;
          for (final form in wordForms(token)) {
            final m = f.name.like('%$form%') | f.brand.like('%$form%');
            any = any == null ? m : any | m;
          }
          final arabic = arabicMatches(token);
          if (arabic.isNotEmpty) any = any! | f.id.isIn(arabic);
          cond = cond & any!;
        }
        return cond;
      })
      ..orderBy([(f) => OrderingTerm.asc(f.name)])
      ..limit(limit);
    return stmt.get();
  }

  static final _normalizedArabic = {
    for (final e in seedFoodArabic.entries) e.key: normalizeArabic(e.value),
  };

  /// Ids of seeded foods whose Arabic names contain [token] (spelling variants are ignored).
  static List<String> arabicMatches(String token) {
    final t = normalizeArabic(token);
    if (t.isEmpty || !RegExp(r'[\u0600-\u06FF]').hasMatch(t)) return const [];
    return [
      for (final e in _normalizedArabic.entries)
        if (e.value.contains(t)) e.key,
    ];
  }

  /// Removes diacritics and unifies alef, ya and ta marbuta forms.
  static String normalizeArabic(String s) => s
      .replaceAll(RegExp(r'[\u064B-\u0652\u0640]'), '')
      .replaceAll(RegExp('[أإآ]'), 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll('ة', 'ه')
      .replaceAll('ؤ', 'و')
      .replaceAll('ئ', 'ي');

  /// The word itself plus simple singular forms: eggs -> egg, tomatoes -> tomato.
  static Set<String> wordForms(String word) => {
        word,
        if (word.length > 3 && word.endsWith('s')) word.substring(0, word.length - 1),
        if (word.length > 4 && word.endsWith('es')) word.substring(0, word.length - 2),
      };

  /// Custom food. Nutrition values are per [servingG] grams. No brand = Generic.
  Future<Food> create({
    required String name,
    String? brand,
    double servingG = 100,
    required double calories,
    double proteinG = 0,
    double carbsG = 0,
    double fatG = 0,
  }) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) throw ArgumentError('Food name is required.');
    if (calories < 0 || servingG <= 0) {
      throw ArgumentError('Calories and serving size must be valid.');
    }
    final cleanBrand = brand?.trim();
    final id = newId();
    await _db.into(_db.foods).insert(FoodsCompanion.insert(
          id: id,
          name: cleanName,
          brand: Value(cleanBrand == null || cleanBrand.isEmpty ? null : cleanBrand),
          servingG: Value(servingG),
          calories: calories,
          proteinG: Value(proteinG),
          carbsG: Value(carbsG),
          fatG: Value(fatG),
          ownerId: Value(_userId),
          updatedAt: Value(nowUtc()),
          dirty: const Value(true),
        ));
    onChanged?.call();
    return (_db.select(_db.foods)..where((f) => f.id.equals(id))).getSingle();
  }
}
