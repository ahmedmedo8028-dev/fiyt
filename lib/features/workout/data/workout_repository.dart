import 'dart:convert';

import 'package:drift/drift.dart';

import '../../../core/db/database.dart';
import '../../../core/db/stamp.dart';
import '../domain/workout_models.dart';

/// Weekly plan, exercise catalog and workout logging.
class WorkoutRepository {
  WorkoutRepository(this._db, this._userId, {this.onChanged});

  final AppDatabase _db;
  final String _userId;
  final void Function()? onChanged;

  // ------------------------------------------------------------ splits

  /// The order splits are listed in; anything else (the Hybrid Athlete presets) follows.
  static const splitOrder = [
    'Push / Pull / Legs',
    'Upper / Lower',
    'Anterior / Posterior',
    'Body Part',
    'Full Body',
    'Arnold',
  ];

  static bool isHybridAthlete(WorkoutSplit s) => s.name.startsWith('Hybrid Athlete');

  /// Every preset split in display order. The old "Hybrid" preset was replaced by the
  /// hybrid week builder, so it is never listed (it may still exist in older databases).
  Future<List<WorkoutSplit>> splits() async {
    final all = await (_db.select(_db.workoutSplits)
          ..where((s) => s.deletedAt.isNull() & s.name.equals('Hybrid').not()))
        .get();
    int rank(WorkoutSplit s) {
      final i = splitOrder.indexWhere(s.name.startsWith);
      return i == -1 ? splitOrder.length : i;
    }

    all.sort((a, b) {
      final r = rank(a).compareTo(rank(b));
      return r != 0 ? r : a.name.compareTo(b.name);
    });
    return all;
  }

  Future<List<SplitDay>> splitDays(String splitId) => (_db.select(_db.splitDays)
        ..where((d) => d.splitId.equals(splitId) & d.deletedAt.isNull())
        ..orderBy([(d) => OrderingTerm.asc(d.dayIndex)]))
      .get();

  Future<List<MuscleGroup>> muscleGroups() => (_db.select(_db.muscleGroups)
        ..where((g) => g.deletedAt.isNull())
        ..orderBy([(g) => OrderingTerm.asc(g.name)]))
      .get();

  Future<String?> _activePlanId() async {
    final row = await (_db.select(_db.userPlans)
          ..where((p) =>
              p.userId.equals(_userId) & p.isActive.equals(true) & p.deletedAt.isNull())
          ..limit(1))
        .getSingleOrNull();
    return row?.id;
  }

  /// Makes [splitId] the weekly plan exactly as the preset lays it out.
  Future<void> applySplit(String splitId) async {
    final template = await splitDays(splitId);
    if (template.isEmpty) throw ArgumentError('Unknown workout split.');
    await applyWeek({for (final t in template) t.dayIndex: t.id});
  }

  /// Every training day of every split, grouped for the "choose your days" screens.
  Future<Map<WorkoutSplit, List<SplitDay>>> trainingDaysBySplit() async {
    final out = <WorkoutSplit, List<SplitDay>>{};
    for (final sp in await splits()) {
      final days = (await splitDays(sp.id)).where((d) => !d.isRest).toList();
      if (days.isNotEmpty) out[sp] = days;
    }
    return out;
  }

  /// Builds the weekly plan from a choice per weekday: [week] maps weekday
  /// (1 = Monday ... 7 = Sunday) to a split day id, or to null for rest. This is how
  /// one split is laid onto the days you train, and how a hybrid week mixes several
  /// splits (for example two Anterior/Posterior days, an Upper day and a Lower day).
  ///
  /// The 7 plan days are reused and updated in place (never duplicated). A day that
  /// keeps the same split day keeps its exercises; a changed day is cleared.
  Future<void> applyWeek(Map<int, String?> week) async {
    if (week.keys.any((w) => w < 1 || w > 7)) throw ArgumentError('Weekday must be 1 to 7.');
    final ids = {for (final id in week.values) if (id != null) id};
    final chosen = <String, SplitDay>{};
    if (ids.isNotEmpty) {
      final rows = await (_db.select(_db.splitDays)
            ..where((d) => d.id.isIn(ids) & d.deletedAt.isNull()))
          .get();
      chosen.addAll({for (final r in rows) r.id: r});
      if (chosen.length != ids.length) throw ArgumentError('Unknown split day.');
    }
    if (chosen.values.every((d) => d.isRest)) {
      throw ArgumentError('Pick at least one training day.');
    }
    // One split for the whole week = that preset; a mix = a custom (hybrid) week.
    final splitIds = {for (final d in chosen.values) d.splitId};
    final planSplitId = splitIds.length == 1 ? splitIds.first : null;

    final now = nowUtc();
    await _db.transaction(() async {
      final activeId = await _activePlanId();
      final planId = activeId ?? newId();
      if (activeId == null) {
        await _db.into(_db.userPlans).insert(UserPlansCompanion.insert(
              id: planId,
              userId: _userId,
              startDate: isoDay(DateTime.now()),
              splitId: Value(planSplitId),
              updatedAt: Value(now),
              dirty: const Value(true),
            ));
      } else {
        await (_db.update(_db.userPlans)..where((p) => p.id.equals(planId))).write(
            UserPlansCompanion(
                splitId: Value(planSplitId), updatedAt: Value(now), dirty: const Value(true)));
      }

      final existing = await (_db.select(_db.planDays)
            ..where((d) => d.planId.equals(planId) & d.deletedAt.isNull()))
          .get();
      final byWeekday = {for (final d in existing) d.weekday: d};

      for (var weekday = 1; weekday <= 7; weekday++) {
        final t = week[weekday] == null ? null : chosen[week[weekday]];
        final label = t?.label ?? 'Rest';
        final isRest = t == null || t.isRest;
        final groups = t?.muscleGroupIds ?? '[]';
        final current = byWeekday[weekday];
        if (current == null) {
          await _db.into(_db.planDays).insert(PlanDaysCompanion.insert(
                id: newId(),
                userId: _userId,
                planId: planId,
                weekday: weekday,
                label: label,
                isRest: Value(isRest),
                muscleGroupIds: Value(groups),
                updatedAt: Value(now),
                dirty: const Value(true),
              ));
        } else {
          final same = current.label == label &&
              current.isRest == isRest &&
              current.muscleGroupIds == groups;
          if (same) continue;
          await (_db.update(_db.planDays)..where((d) => d.id.equals(current.id))).write(
              PlanDaysCompanion(
            label: Value(label),
            isRest: Value(isRest),
            muscleGroupIds: Value(groups),
            updatedAt: Value(now),
            dirty: const Value(true),
          ));
          await _clearDayExercises(current.id, now);
        }
      }
    });
    onChanged?.call();
  }

  /// The split day each weekday of the current plan was built from, for editing the week.
  /// Matches by label and muscle groups; weekdays that match nothing map to null.
  Future<Map<int, String?>> currentWeekChoices() async {
    final planId = await _activePlanId();
    if (planId == null) return const {};
    final days = await (_db.select(_db.planDays)
          ..where((d) => d.planId.equals(planId) & d.deletedAt.isNull()))
        .get();
    final all = await (_db.select(_db.splitDays)..where((d) => d.deletedAt.isNull())).get();
    return {
      for (final d in days)
        d.weekday: d.isRest
            ? null
            : all
                .where((t) =>
                    !t.isRest && t.label == d.label && t.muscleGroupIds == d.muscleGroupIds)
                .firstOrNull
                ?.id,
    };
  }

  Future<void> _clearDayExercises(String planDayId, DateTime now) =>
      (_db.update(_db.planDayExercises)
            ..where((x) => x.planDayId.equals(planDayId) & x.deletedAt.isNull()))
          .write(PlanDayExercisesCompanion(
              deletedAt: Value(now), updatedAt: Value(now), dirty: const Value(true)));

  // ------------------------------------------------------------ week plan

  /// The active weekly plan, live. Null until a split was chosen.
  Stream<WeekPlan?> watchWeek() => _db
          .customSelect(
            '''
SELECT d.id, d.plan_id, d.weekday, d.label, d.is_rest, d.muscle_group_ids,
  (SELECT s.name FROM workout_splits s WHERE s.id = p.split_id) AS split_name,
  (SELECT COUNT(*) FROM plan_day_exercises x
     WHERE x.plan_day_id = d.id AND x.deleted_at IS NULL) AS n
FROM plan_days d JOIN user_plans p ON p.id = d.plan_id
WHERE p.user_id = ?1 AND p.is_active = 1 AND p.deleted_at IS NULL AND d.deleted_at IS NULL
ORDER BY d.weekday''',
            variables: [Variable.withString(_userId)],
            readsFrom: {
              _db.planDays, _db.userPlans, _db.planDayExercises, _db.workoutSplits
            },
          )
          .watch()
          .map((rows) {
        if (rows.isEmpty) return null;
        return WeekPlan(
          planId: rows.first.data['plan_id'] as String,
          splitName: rows.first.data['split_name'] as String?,
          days: [
            for (final r in rows)
              PlanDayInfo(
                id: r.data['id'] as String,
                weekday: (r.data['weekday'] as num).round(),
                label: r.data['label'] as String,
                isRest: r.data['is_rest'] == 1,
                exerciseCount: (r.data['n'] as num).round(),
                muscleGroupIds: decodeIds(r.data['muscle_group_ids']),
              ),
          ],
        );
      });

  /// Rename a day or switch it between training and rest.
  Future<void> updateDay(String planDayId, {String? label, bool? isRest}) async {
    final clean = label?.trim();
    if (clean != null && clean.isEmpty) throw ArgumentError('A day needs a name.');
    await (_db.update(_db.planDays)..where((d) => d.id.equals(planDayId))).write(
        PlanDaysCompanion(
      label: clean == null ? const Value.absent() : Value(clean),
      isRest: isRest == null ? const Value.absent() : Value(isRest),
      updatedAt: Value(nowUtc()),
      dirty: const Value(true),
    ));
    onChanged?.call();
  }

  // ------------------------------------------------------------ plan day exercises

  Selectable<QueryRow> _dayExerciseRows(String planDayId) => _db.customSelect(
        '''
SELECT x.id, x.exercise_id, e.name, e.equipment, x.target_sets, x.rep_min, x.rep_max,
  x.to_failure, x.set_targets
FROM plan_day_exercises x JOIN exercises e ON e.id = x.exercise_id
WHERE x.plan_day_id = ?1 AND x.deleted_at IS NULL
ORDER BY x.position, x.created_at''',
        variables: [Variable.withString(planDayId)],
        readsFrom: {_db.planDayExercises, _db.exercises},
      );

  static List<DayExercise> _mapDayExercises(List<QueryRow> rows) => [
        for (final r in rows)
          DayExercise(
            id: r.data['id'] as String,
            exerciseId: r.data['exercise_id'] as String,
            name: r.data['name'] as String,
            equipment: r.data['equipment'] as String?,
            targetSets: (r.data['target_sets'] as num?)?.round(),
            repMin: (r.data['rep_min'] as num?)?.round(),
            repMax: (r.data['rep_max'] as num?)?.round(),
            toFailure: r.data['to_failure'] == 1,
            setTargets: decodeStrings(r.data['set_targets']),
          ),
      ];

  Stream<List<DayExercise>> watchDayExercises(String planDayId) =>
      _dayExerciseRows(planDayId).watch().map(_mapDayExercises);

  /// Adds an exercise at the end of the day. Returns false when it is already there.
  Future<bool> addExerciseToDay(
    String planDayId,
    String exerciseId, {
    int sets = 3,
    int repMin = 8,
    int repMax = 12,
  }) async {
    final rows = await (_db.select(_db.planDayExercises)
          ..where((x) => x.planDayId.equals(planDayId) & x.deletedAt.isNull()))
        .get();
    if (rows.any((x) => x.exerciseId == exerciseId)) return false;
    final position = rows.isEmpty
        ? 1
        : rows.map((x) => x.position).reduce((a, b) => a > b ? a : b) + 1;
    await _db.into(_db.planDayExercises).insert(PlanDayExercisesCompanion.insert(
          id: newId(),
          userId: _userId,
          planDayId: planDayId,
          exerciseId: exerciseId,
          position: position,
          targetSets: Value(sets),
          repMin: Value(repMin),
          repMax: Value(repMax),
          updatedAt: Value(nowUtc()),
          dirty: const Value(true),
        ));
    onChanged?.call();
    return true;
  }

  /// Sets, and either a rep range (max reps can be "failure") or one rep target per set
  /// (for example 12 / 10 / 8 / F), so you can compare each set with last week.
  Future<void> updateTarget(
    String id, {
    required int sets,
    required int repMin,
    int? repMax,
    bool toFailure = false,
    List<String>? setTargets,
  }) async {
    if (sets < 1 || sets > 20) throw ArgumentError('Sets must be between 1 and 20.');
    final perSet = <String>[];
    if (setTargets != null && setTargets.isNotEmpty) {
      if (setTargets.length != sets) {
        throw ArgumentError('Give a rep target for every set.');
      }
      for (final raw in setTargets) {
        final t = normalizeSetTarget(raw);
        if (t == null) throw ArgumentError('Reps must be a number or F for failure.');
        perSet.add(t);
      }
    } else {
      if (repMin < 1) throw ArgumentError('Min reps must be at least 1.');
      if (!toFailure && (repMax == null || repMax < repMin)) {
        throw ArgumentError('Max reps must be at least min reps (or choose failure).');
      }
    }
    final lo = perSet.isEmpty
        ? repMin
        : perSet.map(int.tryParse).whereType<int>().fold<int?>(
            null, (m, v) => m == null || v < m ? v : m);
    await (_db.update(_db.planDayExercises)..where((x) => x.id.equals(id))).write(
        PlanDayExercisesCompanion(
      targetSets: Value(sets),
      repMin: Value(lo),
      repMax: Value(perSet.isNotEmpty || toFailure ? null : repMax),
      toFailure: Value(perSet.isEmpty && toFailure),
      setTargets: Value(perSet.isEmpty ? null : jsonEncode(perSet)),
      updatedAt: Value(nowUtc()),
      dirty: const Value(true),
    ));
    onChanged?.call();
  }

  Future<void> removeDayExercise(String id) async {
    final now = nowUtc();
    await (_db.update(_db.planDayExercises)..where((x) => x.id.equals(id))).write(
        PlanDayExercisesCompanion(
            deletedAt: Value(now), updatedAt: Value(now), dirty: const Value(true)));
    onChanged?.call();
  }

  // ------------------------------------------------------------ exercise catalog

  /// Global and own exercises. Every word of [query] must be in the name.
  Future<List<ExerciseListItem>> searchExercises(String query,
      {String? muscleGroupId, bool shrugsOnly = false}) async {
    final tokens = query
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList();
    final vars = <Variable>[Variable.withString(_userId)];
    final where = StringBuffer(
        'e.deleted_at IS NULL AND (e.owner_id IS NULL OR e.owner_id = ?1)');
    if (muscleGroupId != null) {
      vars.add(Variable.withString(muscleGroupId));
      where.write(' AND EXISTS (SELECT 1 FROM exercise_muscles m '
          'JOIN muscle_heads h ON h.id = m.muscle_head_id '
          "WHERE m.exercise_id = e.id AND m.role = 'primary' AND m.deleted_at IS NULL "
          'AND h.muscle_group_id = ?${vars.length})');
    }
    if (shrugsOnly) where.write(" AND LOWER(e.name) LIKE '%shrug%'");
    for (final t in tokens) {
      vars.add(Variable.withString('%$t%'));
      where.write(' AND e.name LIKE ?${vars.length}');
    }
    final rows = await _db.customSelect(
      '''
SELECT e.id, e.name, e.equipment,
  (SELECT GROUP_CONCAT(h.name, ', ') FROM exercise_muscles m
     JOIN muscle_heads h ON h.id = m.muscle_head_id
     WHERE m.exercise_id = e.id AND m.role = 'primary' AND m.deleted_at IS NULL) AS heads
FROM exercises e
WHERE $where
ORDER BY e.name''',
      variables: vars,
      readsFrom: {_db.exercises, _db.exerciseMuscles, _db.muscleHeads},
    ).get();
    return [
      for (final r in rows)
        ExerciseListItem(
          id: r.data['id'] as String,
          name: r.data['name'] as String,
          equipment: r.data['equipment'] as String?,
          muscles: (r.data['heads'] as String?) ?? '',
        ),
    ];
  }

  // ------------------------------------------------------------ logging

  /// Starts today's workout (or resumes the one already started for the same plan day).
  /// A null [planDayId] is a free workout without a plan.
  Future<String> startSession({required DateTime day, String? planDayId, String? name}) async {
    final d = isoDay(day);
    final existing = await (_db.select(_db.workoutSessions)
          ..where((s) {
            final base = s.userId.equals(_userId) &
                s.performedOn.equals(d) &
                s.deletedAt.isNull();
            return planDayId == null
                ? base & s.planDayId.isNull()
                : base & s.planDayId.equals(planDayId);
          })
          ..limit(1))
        .getSingleOrNull();
    if (existing != null) return existing.id;

    final id = newId();
    final now = nowUtc();
    await _db.transaction(() async {
      var title = name;
      List<DayExercise> planned = const [];
      if (planDayId != null) {
        planned = _mapDayExercises(await _dayExerciseRows(planDayId).get());
        final dayRow = await (_db.select(_db.planDays)..where((p) => p.id.equals(planDayId)))
            .getSingleOrNull();
        title ??= dayRow?.label;
      }
      await _db.into(_db.workoutSessions).insert(WorkoutSessionsCompanion.insert(
            id: id,
            userId: _userId,
            performedOn: d,
            planDayId: Value(planDayId),
            name: Value(title),
            updatedAt: Value(now),
            dirty: const Value(true),
          ));
      var pos = 1;
      for (final x in planned) {
        await _insertSessionExercise(id, x.exerciseId, pos++, now);
      }
    });
    onChanged?.call();
    return id;
  }

  Future<void> _insertSessionExercise(
      String sessionId, String exerciseId, int position, DateTime now) =>
      _db.into(_db.sessionExercises).insert(SessionExercisesCompanion.insert(
            id: newId(),
            userId: _userId,
            sessionId: sessionId,
            exerciseId: exerciseId,
            position: position,
            updatedAt: Value(now),
            dirty: const Value(true),
          ));

  /// Adds an exercise to a running workout. Returns false when it is already there.
  Future<bool> addExerciseToSession(String sessionId, String exerciseId) async {
    final rows = await (_db.select(_db.sessionExercises)
          ..where((x) => x.sessionId.equals(sessionId) & x.deletedAt.isNull()))
        .get();
    if (rows.any((x) => x.exerciseId == exerciseId)) return false;
    final position = rows.isEmpty
        ? 1
        : rows.map((x) => x.position).reduce((a, b) => a > b ? a : b) + 1;
    await _insertSessionExercise(sessionId, exerciseId, position, nowUtc());
    onChanged?.call();
    return true;
  }

  Stream<SessionView?> watchSession(String sessionId) => _db
          .customSelect(
            '''
SELECT ws.name AS session_name, se.id AS se_id, se.exercise_id, e.name,
  s.id AS set_id, s.set_no, s.reps, s.weight_kg, s.is_warmup, s.is_pr, s.to_failure AS set_failure,
  px.id AS plan_x_id, px.target_sets, px.rep_min, px.rep_max,
  px.to_failure AS plan_failure, px.set_targets
FROM workout_sessions ws
LEFT JOIN session_exercises se ON se.session_id = ws.id AND se.deleted_at IS NULL
LEFT JOIN exercises e ON e.id = se.exercise_id
LEFT JOIN plan_day_exercises px ON px.plan_day_id = ws.plan_day_id
  AND px.exercise_id = se.exercise_id AND px.deleted_at IS NULL
LEFT JOIN sets s ON s.session_exercise_id = se.id AND s.deleted_at IS NULL
WHERE ws.id = ?1 AND ws.deleted_at IS NULL
ORDER BY se.position, s.set_no''',
            variables: [Variable.withString(sessionId)],
            readsFrom: {
              _db.workoutSessions, _db.sessionExercises, _db.exercises, _db.workoutSets,
              _db.planDayExercises
            },
          )
          .watch()
          .map((rows) {
        if (rows.isEmpty) return null;
        final order = <String>[];
        final names = <String, String>{};
        final exIds = <String, String>{};
        final sets = <String, List<LoggedSet>>{};
        final planned = <String, DayExercise>{};
        for (final r in rows) {
          final seId = r.data['se_id'] as String?;
          if (seId == null) continue;
          if (!sets.containsKey(seId)) {
            order.add(seId);
            names[seId] = r.data['name'] as String;
            exIds[seId] = r.data['exercise_id'] as String;
            sets[seId] = [];
            final px = r.data['plan_x_id'] as String?;
            if (px != null) {
              planned[seId] = DayExercise(
                id: px,
                exerciseId: r.data['exercise_id'] as String,
                name: r.data['name'] as String,
                equipment: null,
                targetSets: (r.data['target_sets'] as num?)?.round(),
                repMin: (r.data['rep_min'] as num?)?.round(),
                repMax: (r.data['rep_max'] as num?)?.round(),
                toFailure: r.data['plan_failure'] == 1,
                setTargets: decodeStrings(r.data['set_targets']),
              );
            }
          }
          final setId = r.data['set_id'] as String?;
          if (setId != null) {
            sets[seId]!.add(LoggedSet(
              id: setId,
              setNo: (r.data['set_no'] as num).round(),
              reps: (r.data['reps'] as num?)?.round(),
              weightKg: (r.data['weight_kg'] as num?)?.toDouble(),
              isWarmup: r.data['is_warmup'] == 1,
              isPr: r.data['is_pr'] == 1,
              toFailure: r.data['set_failure'] == 1,
            ));
          }
        }
        return SessionView(
          id: sessionId,
          name: rows.first.data['session_name'] as String?,
          exercises: [
            for (final id in order)
              SessionExerciseView(
                  id: id,
                  exerciseId: exIds[id]!,
                  name: names[id]!,
                  sets: sets[id]!,
                  planned: planned[id]),
          ],
        );
      });

  /// Heaviest working set from your most recent other session with this exercise.
  Future<({double? weightKg, int? reps})?> lastSet(String exerciseId,
      {String? excludeSessionId}) async {
    final rows = await _db.customSelect(
      '''
SELECT s.weight_kg, s.reps
FROM sets s
JOIN session_exercises se ON se.id = s.session_exercise_id
JOIN workout_sessions ws ON ws.id = se.session_id
WHERE s.user_id = ?1 AND se.exercise_id = ?2 AND s.is_warmup = 0
  AND s.deleted_at IS NULL AND ws.deleted_at IS NULL AND ws.id <> ?3
ORDER BY ws.performed_on DESC, ws.updated_at DESC, s.weight_kg DESC, s.reps DESC
LIMIT 1''',
      variables: [
        Variable.withString(_userId),
        Variable.withString(exerciseId),
        Variable.withString(excludeSessionId ?? ''),
      ],
      readsFrom: {_db.workoutSets, _db.sessionExercises, _db.workoutSessions},
    ).get();
    if (rows.isEmpty) return null;
    return (
      weightKg: (rows.first.data['weight_kg'] as num?)?.toDouble(),
      reps: (rows.first.data['reps'] as num?)?.round(),
    );
  }

  /// The working sets of your most recent other workout with this exercise, in order,
  /// so each set can be compared with what you did last time (set 1 vs set 1 ...).
  Future<List<PreviousSet>> previousSets(String exerciseId, {String? excludeSessionId}) async {
    final last = await _db.customSelect(
      '''
SELECT ws.id
FROM workout_sessions ws
JOIN session_exercises se ON se.session_id = ws.id AND se.deleted_at IS NULL
JOIN sets s ON s.session_exercise_id = se.id AND s.deleted_at IS NULL AND s.is_warmup = 0
WHERE ws.user_id = ?1 AND se.exercise_id = ?2 AND ws.deleted_at IS NULL AND ws.id <> ?3
ORDER BY ws.performed_on DESC, ws.updated_at DESC
LIMIT 1''',
      variables: [
        Variable.withString(_userId),
        Variable.withString(exerciseId),
        Variable.withString(excludeSessionId ?? ''),
      ],
      readsFrom: {_db.workoutSessions, _db.sessionExercises, _db.workoutSets},
    ).get();
    if (last.isEmpty) return const [];
    final rows = await _db.customSelect(
      '''
SELECT s.reps, s.weight_kg, s.to_failure
FROM sets s JOIN session_exercises se ON se.id = s.session_exercise_id
WHERE se.session_id = ?1 AND se.exercise_id = ?2 AND se.deleted_at IS NULL
  AND s.deleted_at IS NULL AND s.is_warmup = 0
ORDER BY s.set_no''',
      variables: [
        Variable.withString(last.first.data['id'] as String),
        Variable.withString(exerciseId),
      ],
      readsFrom: {_db.workoutSets, _db.sessionExercises},
    ).get();
    return [
      for (final r in rows)
        PreviousSet(
          reps: (r.data['reps'] as num?)?.round(),
          weightKg: (r.data['weight_kg'] as num?)?.toDouble(),
          toFailure: r.data['to_failure'] == 1,
        ),
    ];
  }

  /// Logs one set. A working set heavier than every earlier working set of the same
  /// exercise is flagged as a personal record (the very first time is not a PR).
  Future<bool> addSet(
    String sessionExerciseId, {
    required int reps,
    double? weightKg,
    bool isWarmup = false,
    bool toFailure = false,
  }) async {
    if (reps < 0 || (weightKg != null && weightKg < 0)) {
      throw ArgumentError('Reps and weight cannot be negative.');
    }
    final se = await (_db.select(_db.sessionExercises)
          ..where((x) => x.id.equals(sessionExerciseId)))
        .getSingle();

    var isPr = false;
    if (!isWarmup && weightKg != null && weightKg > 0) {
      final prev = await _db.customSelect(
        '''
SELECT MAX(s.weight_kg) AS best
FROM sets s JOIN session_exercises x ON x.id = s.session_exercise_id
WHERE s.user_id = ?1 AND x.exercise_id = ?2 AND s.is_warmup = 0 AND s.deleted_at IS NULL''',
        variables: [Variable.withString(_userId), Variable.withString(se.exerciseId)],
        readsFrom: {_db.workoutSets, _db.sessionExercises},
      ).getSingle();
      final best = (prev.data['best'] as num?)?.toDouble();
      isPr = best != null && weightKg > best;
    }

    final existing = await (_db.select(_db.workoutSets)
          ..where((s) => s.sessionExerciseId.equals(sessionExerciseId) & s.deletedAt.isNull()))
        .get();
    final setNo = existing.isEmpty
        ? 1
        : existing.map((s) => s.setNo).reduce((a, b) => a > b ? a : b) + 1;
    await _db.into(_db.workoutSets).insert(WorkoutSetsCompanion.insert(
          id: newId(),
          userId: _userId,
          sessionExerciseId: sessionExerciseId,
          setNo: setNo,
          reps: Value(reps),
          weightKg: Value(weightKg),
          isWarmup: Value(isWarmup),
          isPr: Value(isPr),
          toFailure: Value(toFailure),
          updatedAt: Value(nowUtc()),
          dirty: const Value(true),
        ));
    onChanged?.call();
    return isPr;
  }

  Future<void> removeSet(String setId) async {
    final now = nowUtc();
    await (_db.update(_db.workoutSets)..where((s) => s.id.equals(setId))).write(
        WorkoutSetsCompanion(
            deletedAt: Value(now), updatedAt: Value(now), dirty: const Value(true)));
    onChanged?.call();
  }

  Future<void> finishSession(String sessionId, {int? durationMin}) async {
    await (_db.update(_db.workoutSessions)..where((s) => s.id.equals(sessionId))).write(
        WorkoutSessionsCompanion(
      durationMin: Value(durationMin),
      updatedAt: Value(nowUtc()),
      dirty: const Value(true),
    ));
    onChanged?.call();
  }
}
