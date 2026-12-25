const cardioActivities = [
  'Walking', 'Running', 'Cycling', 'Swimming', 'Rowing',
  'Elliptical', 'Jump rope', 'Stair climber', 'Hyrox', 'CrossFit',
  'Calisthenics', 'Kickboxing', 'MMA', 'Jiu-Jitsu', 'Other',
];

const cardioIntensities = ['Light', 'Moderate', 'Hard'];

class CardioEntry {
  const CardioEntry({
    required this.id,
    required this.day,
    required this.kind,
    required this.activity,
    required this.durationSec,
    required this.distanceM,
    required this.reps,
    required this.intensity,
  });

  final String id;
  final String day; // yyyy-mm-dd
  final String kind; // cardio | hiit
  final String activity;
  final int? durationSec;
  final int? distanceM;
  final int? reps; // rounds for HIIT
  final String? intensity;

  bool get isHiit => kind == 'hiit';

  int get minutes => ((durationSec ?? 0) / 60).round();

  String get summary {
    final parts = <String>[
      if ((durationSec ?? 0) > 0) '$minutes min',
      if ((distanceM ?? 0) > 0) '${((distanceM ?? 0) / 1000).toStringAsFixed(1)} km',
      if (isHiit && (reps ?? 0) > 0) '$reps rounds',
      if (intensity != null) intensity!,
    ];
    return parts.join(' · ');
  }
}

class CardioWeek {
  const CardioWeek({required this.sessions, required this.minutes, required this.hiitSessions});

  final int sessions;
  final int minutes;
  final int hiitSessions;
}

class SavedProtocol {
  const SavedProtocol(
      {required this.id,
      required this.name,
      required this.workSec,
      required this.restSec,
      required this.rounds});

  final String id, name;
  final int workSec, restSec, rounds;
}
