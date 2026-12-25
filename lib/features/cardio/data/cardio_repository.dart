import 'package:drift/drift.dart';

import '../../../core/db/database.dart';
import '../../../core/db/stamp.dart';
import '../domain/cardio_models.dart';

/// Cardio and HIIT logs plus the user's saved HIIT protocols.
class CardioRepository {
  CardioRepository(this._db, this._userId, {this.onChanged});

  final AppDatabase _db;
  final String _userId;
  final void Function()? onChanged;

  Future<void> _insert({
    required String kind,
    required String activity,
    required DateTime day,
    int? durationSec,
    int? distanceM,
    int? reps,
    String? intensity,
  }) async {
    await _db.into(_db.cardioLogs).insert(CardioLogsCompanion.insert(
          id: newId(),
          userId: _userId,
          performedOn: isoDay(day),
          kind: kind,
          activity: activity,
          durationSec: Value(durationSec),
          distanceM: Value(distanceM),
          reps: Value(reps),
          intensity: Value(intensity),
          updatedAt: Value(nowUtc()),
          dirty: const Value(true),
        ));
    onChanged?.call();
  }

  /// Steady cardio such as a run or a bike ride.
  Future<void> logCardio({
    required String activity,
    required int minutes,
    double? distanceKm,
    String? intensity,
    DateTime? day,
  }) {
    if (minutes < 1) throw ArgumentError('Enter how many minutes you trained.');
    if (distanceKm != null && distanceKm < 0) throw ArgumentError('Distance cannot be negative.');
    return _insert(
      kind: 'cardio',
      activity: activity,
      day: day ?? DateTime.now(),
      durationSec: minutes * 60,
      distanceM: distanceKm == null || distanceKm == 0 ? null : (distanceKm * 1000).round(),
      intensity: intensity,
    );
  }

  /// A finished (or ended early) HIIT session.
  Future<void> logHiit({
    required String name,
    required int durationSec,
    required int rounds,
    DateTime? day,
  }) {
    if (durationSec < 1) throw ArgumentError('A session needs a duration.');
    return _insert(
      kind: 'hiit',
      activity: name,
      day: day ?? DateTime.now(),
      durationSec: durationSec,
      reps: rounds,
    );
  }

  Future<void> deleteLog(String id) async {
    final now = nowUtc();
    await (_db.update(_db.cardioLogs)..where((c) => c.id.equals(id))).write(
        CardioLogsCompanion(
            deletedAt: Value(now), updatedAt: Value(now), dirty: const Value(true)));
    onChanged?.call();
  }

  /// Newest first. [days] looks back from today.
  Stream<List<CardioEntry>> watchRecent({int days = 30, DateTime? today}) {
    final from = isoDay((today ?? DateTime.now()).subtract(Duration(days: days)));
    return (_db.select(_db.cardioLogs)
          ..where((c) =>
              c.userId.equals(_userId) &
              c.deletedAt.isNull() &
              c.performedOn.isBiggerOrEqualValue(from))
          ..orderBy([
            (c) => OrderingTerm.desc(c.performedOn),
            (c) => OrderingTerm.desc(c.updatedAt),
          ]))
        .watch()
        .map((rows) => [
              for (final r in rows)
                CardioEntry(
                  id: r.id,
                  day: r.performedOn,
                  kind: r.kind,
                  activity: r.activity,
                  durationSec: r.durationSec,
                  distanceM: r.distanceM,
                  reps: r.reps,
                  intensity: r.intensity,
                ),
            ]);
  }

  /// Sessions and minutes of the 7 days ending on [today].
  static CardioWeek weekOf(List<CardioEntry> entries, {DateTime? today}) {
    final t = today ?? DateTime.now();
    final from = isoDay(t.subtract(const Duration(days: 6)));
    final to = isoDay(t);
    final week = entries.where((e) => e.day.compareTo(from) >= 0 && e.day.compareTo(to) <= 0);
    return CardioWeek(
      sessions: week.length,
      minutes: week.fold(0, (s, e) => s + e.minutes),
      hiitSessions: week.where((e) => e.isHiit).length,
    );
  }

  // ------------------------------------------------------------ saved HIIT protocols

  Stream<List<SavedProtocol>> watchProtocols() => (_db.select(_db.hiitProtocols)
        ..where((p) => p.userId.equals(_userId) & p.deletedAt.isNull())
        ..orderBy([(p) => OrderingTerm.asc(p.name)]))
      .watch()
      .map((rows) => [
            for (final r in rows)
              SavedProtocol(
                  id: r.id,
                  name: r.name,
                  workSec: r.workSec,
                  restSec: r.restSec,
                  rounds: r.rounds),
          ]);

  Future<void> saveProtocol(
      {required String name,
      required int workSec,
      required int restSec,
      required int rounds}) async {
    final clean = name.trim();
    if (clean.isEmpty) throw ArgumentError('Give the protocol a name.');
    if (workSec < 1 || restSec < 0 || rounds < 1) throw ArgumentError('Invalid protocol.');
    await _db.into(_db.hiitProtocols).insert(HiitProtocolsCompanion.insert(
          id: newId(),
          userId: _userId,
          name: clean,
          workSec: workSec,
          restSec: restSec,
          rounds: rounds,
          updatedAt: Value(nowUtc()),
          dirty: const Value(true),
        ));
    onChanged?.call();
  }

  Future<void> deleteProtocol(String id) async {
    final now = nowUtc();
    await (_db.update(_db.hiitProtocols)..where((p) => p.id.equals(id))).write(
        HiitProtocolsCompanion(
            deletedAt: Value(now), updatedAt: Value(now), dirty: const Value(true)));
    onChanged?.call();
  }
}
