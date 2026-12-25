/// Where step counts come from. Manual entry works today; Apple Health and
/// Google Health Connect plug in here once the phone build adds the `health` package.
abstract interface class StepsSource {
  /// Label stored with the numbers ("health", "manual", ...).
  String get name;

  /// Steps for [day], or null when the source has no data for it.
  Future<int?> stepsFor(DateTime day);
}

class DayStepsInfo {
  const DayStepsInfo(this.day, this.steps);

  final DateTime day;
  final int steps;
}

class StepsWeek {
  const StepsWeek({required this.days, required this.average, required this.goalDays});

  final List<DayStepsInfo> days; // oldest first, one entry per calendar day (0 if none)
  final int average; // over days that have data (0 when none)
  final int goalDays; // days that reached the goal
}
