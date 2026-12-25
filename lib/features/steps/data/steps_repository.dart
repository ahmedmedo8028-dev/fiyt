import 'package:drift/drift.dart';

import '../../../core/db/database.dart';
import '../../../core/db/stamp.dart';
import '../domain/steps_source.dart';

class StepsRepository {
  StepsRepository(this._db, this._userId, {this.onChanged});

  final AppDatabase _db;
  final String _userId;
  final void Function()? onChanged;

  /// Sets the total for [day]. One row per user and day, revived if it was deleted.
  Future<void> setSteps(DateTime day, int steps, {String source = 'manual'}) async {
    if (steps < 0 || steps > 200000) {
      throw ArgumentError('Steps must be between 0 and 200,000.');
    }
    await _db.into(_db.dailySteps).insertOnConflictUpdate(DailyStepsCompanion.insert(
          userId: _userId,
          day: isoDay(day),
          steps: steps,
          source: Value(source),
          updatedAt: Value(nowUtc()),
          deletedAt: const Value(null),
          dirty: const Value(true),
        ));
    onChanged?.call();
  }

  /// Adds to today's (or [day]'s) total, for the quick +500 / +1,000 buttons.
  Future<int> addSteps(DateTime day, int delta) async {
    final current = await stepsFor(day) ?? 0;
    final next = (current + delta).clamp(0, 200000).toInt();
    await setSteps(day, next);
    return next;
  }

  Future<int?> stepsFor(DateTime day) async {
    final row = await (_db.select(_db.dailySteps)
          ..where((s) =>
              s.userId.equals(_userId) & s.day.equals(isoDay(day)) & s.deletedAt.isNull()))
        .getSingleOrNull();
    return row?.steps;
  }

  /// Copies steps from [source] for the last [days] days (today included).
  /// The source wins over a manual number, and never replaces a higher
  /// number that another source already stored for the same day.
  Future<int> importFrom(StepsSource source, {int days = 7, DateTime? today}) async {
    final t = today ?? DateTime.now();
    var imported = 0;
    for (var i = 0; i < days; i++) {
      final d = DateTime(t.year, t.month, t.day - i);
      final value = await source.stepsFor(d);
      if (value == null) continue;
      final row = await (_db.select(_db.dailySteps)
            ..where((s) =>
                s.userId.equals(_userId) & s.day.equals(isoDay(d)) & s.deletedAt.isNull()))
          .getSingleOrNull();
      if (row != null && row.source != 'manual' && row.steps > value) continue;
      await setSteps(d, value, source: source.name);
      imported++;
    }
    return imported;
  }

  /// The [days] days ending on [today], oldest first, with the goal in effect today.
  Stream<StepsWeek> watchWeek({required int? goal, int days = 7, DateTime? today}) {
    final t = today ?? DateTime.now();
    final first = DateTime(t.year, t.month, t.day - (days - 1));
    return (_db.select(_db.dailySteps)
          ..where((s) =>
              s.userId.equals(_userId) &
              s.deletedAt.isNull() &
              s.day.isBiggerOrEqualValue(isoDay(first)) &
              s.day.isSmallerOrEqualValue(isoDay(t))))
        .watch()
        .map((rows) {
      final byDay = {for (final r in rows) r.day: r.steps};
      final list = [
        for (var i = 0; i < days; i++)
          () {
            final d = DateTime(first.year, first.month, first.day + i);
            return DayStepsInfo(d, byDay[isoDay(d)] ?? 0);
          }(),
      ];
      final withData = list.where((d) => d.steps > 0).toList();
      final avg = withData.isEmpty
          ? 0
          : (withData.fold<int>(0, (s, d) => s + d.steps) / withData.length).round();
      final hit = goal == null ? 0 : list.where((d) => d.steps >= goal).length;
      return StepsWeek(days: list, average: avg, goalDays: hit);
    });
  }
}
