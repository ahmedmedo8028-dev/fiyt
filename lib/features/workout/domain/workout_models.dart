import 'dart:convert';

const weekdayNames = [
  'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'
];

/// One day of the weekly plan (weekday 1 = Monday ... 7 = Sunday).
class PlanDayInfo {
  const PlanDayInfo({
    required this.id,
    required this.weekday,
    required this.label,
    required this.isRest,
    required this.exerciseCount,
    required this.muscleGroupIds,
  });

  final String id;
  final int weekday;
  final String label;
  final bool isRest;
  final int exerciseCount;
  final List<String> muscleGroupIds;

  String get weekdayName => weekdayNames[weekday - 1];
}

class WeekPlan {
  const WeekPlan({required this.planId, required this.splitName, required this.days});

  final String planId;
  final String? splitName; // null = custom plan
  final List<PlanDayInfo> days;

  PlanDayInfo? dayFor(int weekday) {
    for (final d in days) {
      if (d.weekday == weekday) return d;
    }
    return null;
  }
}

/// An exercise on a plan day with its targets.
class DayExercise {
  const DayExercise({
    required this.id,
    required this.exerciseId,
    required this.name,
    required this.equipment,
    required this.targetSets,
    required this.repMin,
    required this.repMax,
    this.toFailure = false,
    this.setTargets = const [],
  });

  final String id; // plan_day_exercises.id
  final String exerciseId;
  final String name;
  final String? equipment;
  final int? targetSets;
  final int? repMin;
  final int? repMax;

  /// The top of the rep range is "failure" (repMax is null then).
  final bool toFailure;

  /// Rep target for each set, e.g. ['12', '10', 'F']; empty = use the range.
  final List<String> setTargets;

  String get target {
    final sets = targetSets;
    if (sets == null) return '';
    if (setTargets.isNotEmpty) return '$sets × ${setTargets.join(' / ')}';
    final lo = repMin, hi = repMax;
    if (toFailure) return lo == null ? '$sets × F' : '$sets × $lo–F';
    if (lo == null) return '$sets sets';
    return hi == null || hi == lo ? '$sets × $lo' : '$sets × $lo–$hi';
  }

  /// Rep target for the set with this 1-based number, if the plan has one.
  String? targetForSet(int setNo) {
    if (setTargets.isNotEmpty) {
      return setNo <= setTargets.length ? setTargets[setNo - 1] : null;
    }
    final lo = repMin;
    if (lo == null) return null;
    if (toFailure) return '$lo–F';
    final hi = repMax;
    return hi == null || hi == lo ? '$lo' : '$lo–$hi';
  }
}

/// Reads one rep target typed by the user: a number of reps, or failure
/// ("F", "failure", "فشل"). Returns the stored form ('12' or 'F'), or null when invalid.
String? normalizeSetTarget(String raw) {
  final t = raw.trim().toLowerCase();
  if (t == 'f' || t == 'failure' || t == 'فشل') return 'F';
  final n = int.tryParse(t);
  if (n == null || n < 1 || n > 999) return null;
  return '$n';
}

List<String> decodeStrings(Object? json) {
  if (json is! String || json.isEmpty) return const [];
  try {
    return (jsonDecode(json) as List).map((e) => '$e').toList();
  } catch (_) {
    return const [];
  }
}

/// A row in the exercise picker.
class ExerciseListItem {
  const ExerciseListItem({
    required this.id,
    required this.name,
    required this.equipment,
    required this.muscles,
  });

  final String id;
  final String name;
  final String? equipment;
  final String muscles; // primary muscle heads, e.g. "Upper Chest"

  String get subtitle =>
      [if (equipment != null) equipment!, if (muscles.isNotEmpty) muscles].join(' · ');
}

class LoggedSet {
  const LoggedSet({
    required this.id,
    required this.setNo,
    required this.reps,
    required this.weightKg,
    required this.isWarmup,
    required this.isPr,
    this.toFailure = false,
  });

  final String id;
  final int setNo;
  final int? reps;
  final double? weightKg;
  final bool isWarmup;
  final bool isPr;
  final bool toFailure;

  String get text {
    final w = weightKg;
    final weight = w == null
        ? 'BW'
        : '${w == w.roundToDouble() ? w.round() : w} kg';
    return '$weight × ${reps ?? 0}${toFailure ? ' (failure)' : ''}';
  }
}

class SessionExerciseView {
  const SessionExerciseView({
    required this.id,
    required this.exerciseId,
    required this.name,
    required this.sets,
    this.planned,
  });

  final String id; // session_exercises.id
  final String exerciseId;
  final String name;
  final List<LoggedSet> sets;

  /// The plan's targets for this exercise (null for exercises added during the workout).
  final DayExercise? planned;
}

/// One working set of an earlier workout, for "last time" comparisons.
class PreviousSet {
  const PreviousSet({required this.reps, required this.weightKg, required this.toFailure});

  final int? reps;
  final double? weightKg;
  final bool toFailure;
}

class SessionView {
  const SessionView({required this.id, required this.name, required this.exercises});

  final String id;
  final String? name;
  final List<SessionExerciseView> exercises;
}

List<String> decodeIds(Object? json) {
  if (json is! String || json.isEmpty) return const [];
  try {
    return (jsonDecode(json) as List).cast<String>();
  } catch (_) {
    return const [];
  }
}
