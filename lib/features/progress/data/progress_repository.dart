import 'package:drift/drift.dart';

import '../../../core/db/database.dart';
import '../../../core/db/stamp.dart';
import '../domain/progress_math.dart';

class DayCalories {
  const DayCalories(this.day, this.kcal);

  final DateTime day;
  final double kcal;
}

class PersonalRecord {
  const PersonalRecord(
      {required this.exercise, required this.weightKg, required this.reps, required this.day});

  final String exercise;
  final double weightKg;
  final int reps;
  final String day;
}

class TrainingSummary {
  const TrainingSummary({required this.sessions, required this.sets, required this.records});

  final int sessions; // workouts in the period
  final int sets; // working sets in the period
  final List<PersonalRecord> records; // newest first
}

/// Read-side queries for the Progress screen.
class ProgressRepository {
  ProgressRepository(this._db, this._userId);

  final AppDatabase _db;
  final String _userId;

  Stream<List<WeightPoint>> watchWeights() => (_db.select(_db.weightLogs)
        ..where((w) => w.userId.equals(_userId) & w.deletedAt.isNull())
        ..orderBy([(w) => OrderingTerm.asc(w.loggedOn)]))
      .watch()
      .map((rows) => [
            for (final r in rows) WeightPoint(DateTime.parse(r.loggedOn), r.weightKg),
          ]);

  /// Calories eaten per day for the [days] days ending on [today]; days without food are 0.
  Stream<List<DayCalories>> watchCalories({int days = 14, DateTime? today}) {
    final t = today ?? DateTime.now();
    final first = DateTime(t.year, t.month, t.day - (days - 1));
    return _db
        .customSelect(
          'SELECT logged_on, SUM(calories) AS kcal FROM food_entries '
          'WHERE user_id = ?1 AND deleted_at IS NULL AND logged_on >= ?2 AND logged_on <= ?3 '
          'GROUP BY logged_on',
          variables: [
            Variable.withString(_userId),
            Variable.withString(isoDay(first)),
            Variable.withString(isoDay(t)),
          ],
          readsFrom: {_db.foodEntries},
        )
        .watch()
        .map((rows) {
      final byDay = {
        for (final r in rows) r.data['logged_on'] as String: (r.data['kcal'] as num).toDouble(),
      };
      return [
        for (var i = 0; i < days; i++)
          () {
            final d = DateTime(first.year, first.month, first.day + i);
            return DayCalories(d, byDay[isoDay(d)] ?? 0);
          }(),
      ];
    });
  }

  /// Workouts, working sets and the newest personal records of the last [days] days.
  Stream<TrainingSummary> watchTraining({int days = 30, DateTime? today}) {
    final t = today ?? DateTime.now();
    final from = isoDay(DateTime(t.year, t.month, t.day - (days - 1)));
    final to = isoDay(t);
    return _db
        .customSelect(
          '''
SELECT
  (SELECT COUNT(*) FROM workout_sessions ws
     WHERE ws.user_id = ?1 AND ws.deleted_at IS NULL
       AND ws.performed_on >= ?2 AND ws.performed_on <= ?3
       AND EXISTS (SELECT 1 FROM session_exercises se
                   JOIN sets s ON s.session_exercise_id = se.id AND s.deleted_at IS NULL
                   WHERE se.session_id = ws.id AND se.deleted_at IS NULL)) AS sessions,
  (SELECT COUNT(*) FROM sets s
     JOIN session_exercises se ON se.id = s.session_exercise_id
     JOIN workout_sessions ws ON ws.id = se.session_id
     WHERE s.user_id = ?1 AND s.deleted_at IS NULL AND s.is_warmup = 0
       AND ws.deleted_at IS NULL AND ws.performed_on >= ?2 AND ws.performed_on <= ?3) AS sets''',
          variables: [
            Variable.withString(_userId),
            Variable.withString(from),
            Variable.withString(to),
          ],
          readsFrom: {_db.workoutSessions, _db.sessionExercises, _db.workoutSets},
        )
        .watch()
        .asyncMap((rows) async {
      final records = await _records();
      return TrainingSummary(
        sessions: (rows.first.data['sessions'] as num).round(),
        sets: (rows.first.data['sets'] as num).round(),
        records: records,
      );
    });
  }

  Future<List<PersonalRecord>> _records({int limit = 5}) async {
    final rows = await _db.customSelect(
      '''
SELECT e.name, s.weight_kg, s.reps, ws.performed_on
FROM sets s
JOIN session_exercises se ON se.id = s.session_exercise_id
JOIN workout_sessions ws ON ws.id = se.session_id
JOIN exercises e ON e.id = se.exercise_id
WHERE s.user_id = ?1 AND s.is_pr = 1 AND s.deleted_at IS NULL AND ws.deleted_at IS NULL
ORDER BY ws.performed_on DESC, s.updated_at DESC
LIMIT ?2''',
      variables: [Variable.withString(_userId), Variable.withInt(limit)],
      readsFrom: {_db.workoutSets, _db.sessionExercises, _db.workoutSessions, _db.exercises},
    ).get();
    return [
      for (final r in rows)
        PersonalRecord(
          exercise: r.data['name'] as String,
          weightKg: (r.data['weight_kg'] as num).toDouble(),
          reps: (r.data['reps'] as num?)?.round() ?? 0,
          day: r.data['performed_on'] as String,
        ),
    ];
  }
}
