/// Pure helpers for the Progress screen.
class WeightPoint {
  const WeightPoint(this.day, this.kg);

  final DateTime day;
  final double kg;
}

class WeekAverage {
  const WeekAverage(this.weekStart, this.avgKg, this.count);

  final DateTime weekStart; // Monday
  final double avgKg;
  final int count;
}

DateTime mondayOf(DateTime d) =>
    DateTime(d.year, d.month, d.day - (d.weekday - DateTime.monday));

/// Average weight per calendar week (Monday start), oldest first.
/// Daily weight jumps with water and food, so weekly averages show the real trend.
List<WeekAverage> weeklyAverages(List<WeightPoint> points) {
  final sums = <DateTime, List<double>>{};
  for (final p in points) {
    sums.putIfAbsent(mondayOf(p.day), () => []).add(p.kg);
  }
  final weeks = sums.keys.toList()..sort();
  return [
    for (final w in weeks)
      WeekAverage(w, sums[w]!.reduce((a, b) => a + b) / sums[w]!.length, sums[w]!.length),
  ];
}

class WeightTrend {
  const WeightTrend(this.kgPerWeek, this.pctPerWeek);

  final double kgPerWeek; // negative = losing
  final double pctPerWeek; // of body weight
}

/// Change per week between the last two weekly averages; null with fewer than two weeks.
WeightTrend? weightTrend(List<WeekAverage> weeks) {
  if (weeks.length < 2) return null;
  final a = weeks[weeks.length - 2], b = weeks.last;
  final gapWeeks = b.weekStart.difference(a.weekStart).inDays / 7;
  if (gapWeeks <= 0) return null;
  final perWeek = (b.avgKg - a.avgKg) / gapWeeks;
  return WeightTrend(perWeek, a.avgKg == 0 ? 0 : perWeek / a.avgKg * 100);
}

/// Gentle note when the pace is outside 0.5-1% of body weight per week
/// for losing, or above 1% for gaining. Null when the pace is fine.
String? paceNote(WeightTrend t) {
  if (t.pctPerWeek <= -1.0) {
    return 'You are losing faster than 1% of body weight per week. '
        'A slower pace protects muscle and energy.';
  }
  if (t.pctPerWeek >= 1.0) {
    return 'You are gaining faster than 1% of body weight per week. '
        'A faster gain usually adds more fat than muscle.';
  }
  return null;
}

String signed(double v, {int digits = 1}) =>
    '${v > 0 ? '+' : v < 0 ? '−' : ''}${v.abs().toStringAsFixed(digits)}';
