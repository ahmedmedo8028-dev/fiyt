/// Pure interval-timer logic (no Flutter), so it can be tested without a screen.
enum HiitPhaseKind { prepare, work, rest }

class HiitPhase {
  const HiitPhase(this.kind, this.seconds, this.round);

  final HiitPhaseKind kind;
  final int seconds;
  final int round; // 1-based, 0 for the get-ready phase

  @override
  String toString() => '${kind.name}($seconds, r$round)';
}

class HiitProgress {
  const HiitProgress(this.phase, this.remaining, this.index);

  final HiitPhase phase;
  final int remaining; // seconds left in this phase
  final int index; // position in the phase list
}

class HiitPreset {
  const HiitPreset(this.name, this.workSec, this.restSec, this.rounds);

  final String name;
  final int workSec, restSec, rounds;
}

const hiitPresets = [
  HiitPreset('Tabata', 20, 10, 8),
  HiitPreset('30 / 30', 30, 30, 10),
  HiitPreset('40 / 20', 40, 20, 10),
  HiitPreset('45 / 15', 45, 15, 8),
];

/// Get ready, then work/rest for each round. No rest after the last round and
/// no rest phases at all when [restSec] is 0.
List<HiitPhase> buildHiitPhases({
  required int workSec,
  required int restSec,
  required int rounds,
  int prepareSec = 5,
}) {
  if (workSec < 1) throw ArgumentError('Work time must be at least 1 second.');
  if (restSec < 0) throw ArgumentError('Rest time cannot be negative.');
  if (rounds < 1 || rounds > 99) throw ArgumentError('Rounds must be between 1 and 99.');
  return [
    if (prepareSec > 0) HiitPhase(HiitPhaseKind.prepare, prepareSec, 0),
    for (var r = 1; r <= rounds; r++) ...[
      HiitPhase(HiitPhaseKind.work, workSec, r),
      if (restSec > 0 && r < rounds) HiitPhase(HiitPhaseKind.rest, restSec, r),
    ],
  ];
}

int hiitTotalSeconds(List<HiitPhase> phases) =>
    phases.fold(0, (sum, p) => sum + p.seconds);

/// Where the timer is after [elapsedSec] seconds; null once everything is finished.
HiitProgress? hiitProgressAt(List<HiitPhase> phases, int elapsedSec) {
  var start = 0;
  for (var i = 0; i < phases.length; i++) {
    final end = start + phases[i].seconds;
    if (elapsedSec < end) return HiitProgress(phases[i], end - elapsedSec, i);
    start = end;
  }
  return null;
}

/// Work phases that were fully finished after [elapsedSec] seconds.
int hiitCompletedRounds(List<HiitPhase> phases, int elapsedSec) {
  var start = 0, done = 0;
  for (final p in phases) {
    start += p.seconds;
    if (p.kind == HiitPhaseKind.work && start <= elapsedSec) done++;
  }
  return done;
}
