import 'package:drift/native.dart';
import 'package:fitness_app/core/db/database.dart';
import 'package:fitness_app/features/cardio/data/cardio_repository.dart';
import 'package:fitness_app/features/cardio/domain/hiit_timer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('HIIT timer logic', () {
    test('phases: get ready, then work/rest per round, no rest after the last round', () {
      final p = buildHiitPhases(workSec: 20, restSec: 10, rounds: 3);
      expect(p.map((x) => x.kind), [
        HiitPhaseKind.prepare,
        HiitPhaseKind.work, HiitPhaseKind.rest,
        HiitPhaseKind.work, HiitPhaseKind.rest,
        HiitPhaseKind.work,
      ]);
      expect(hiitTotalSeconds(p), 5 + 20 + 10 + 20 + 10 + 20);
    });

    test('no rest phases when rest is 0, and get-ready can be turned off', () {
      final p = buildHiitPhases(workSec: 30, restSec: 0, rounds: 2, prepareSec: 0);
      expect(p.map((x) => x.kind), [HiitPhaseKind.work, HiitPhaseKind.work]);
    });

    test('invalid settings are rejected', () {
      expect(() => buildHiitPhases(workSec: 0, restSec: 10, rounds: 3), throwsArgumentError);
      expect(() => buildHiitPhases(workSec: 20, restSec: -1, rounds: 3), throwsArgumentError);
      expect(() => buildHiitPhases(workSec: 20, restSec: 10, rounds: 0), throwsArgumentError);
      expect(() => buildHiitPhases(workSec: 20, restSec: 10, rounds: 100), throwsArgumentError);
    });

    test('progress at a given second, and null when finished', () {
      final p = buildHiitPhases(workSec: 20, restSec: 10, rounds: 2); // 5 + 20 + 10 + 20 = 55
      var at = hiitProgressAt(p, 0)!;
      expect((at.phase.kind, at.remaining, at.index), (HiitPhaseKind.prepare, 5, 0));
      at = hiitProgressAt(p, 5)!;
      expect((at.phase.kind, at.remaining, at.phase.round), (HiitPhaseKind.work, 20, 1));
      at = hiitProgressAt(p, 24)!;
      expect((at.phase.kind, at.remaining), (HiitPhaseKind.work, 1));
      at = hiitProgressAt(p, 25)!;
      expect((at.phase.kind, at.remaining), (HiitPhaseKind.rest, 10));
      at = hiitProgressAt(p, 54)!;
      expect((at.phase.kind, at.remaining, at.phase.round), (HiitPhaseKind.work, 1, 2));
      expect(hiitProgressAt(p, 55), isNull);
    });

    test('completed rounds only count finished work phases', () {
      final p = buildHiitPhases(workSec: 20, restSec: 10, rounds: 3);
      // work 1 ends at 25, work 2 at 55, work 3 at 85
      expect(hiitCompletedRounds(p, 24), 0);
      expect(hiitCompletedRounds(p, 25), 1);
      expect(hiitCompletedRounds(p, 60), 2);
      expect(hiitCompletedRounds(p, 85), 3);
      expect(hiitCompletedRounds(p, 500), 3);
    });
  });

  group('CardioRepository', () {
    late AppDatabase db;
    late CardioRepository repo;
    final today = DateTime(2026, 12, 25);

    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      repo = CardioRepository(db, 'u1');
    });
    tearDown(() => db.close());

    test('logs cardio and HIIT and summarises the week', () async {
      await repo.logCardio(
          activity: 'Running', minutes: 30, distanceKm: 5.2, intensity: 'Moderate', day: today);
      await repo.logHiit(name: 'Tabata', durationSec: 240, rounds: 8, day: today);
      await repo.logCardio(
          activity: 'Walking', minutes: 45, day: today.subtract(const Duration(days: 10)));

      final entries = await repo.watchRecent(today: today).first;
      expect(entries, hasLength(3));
      final run = entries.firstWhere((e) => e.activity == 'Running');
      expect(run.summary, '30 min · 5.2 km · Moderate');
      final hiit = entries.firstWhere((e) => e.isHiit);
      expect(hiit.summary, '4 min · 8 rounds');

      final week = CardioRepository.weekOf(entries, today: today);
      expect((week.sessions, week.minutes, week.hiitSessions), (2, 34, 1));
    });

    test('validation and deleting', () async {
      expect(() => repo.logCardio(activity: 'Running', minutes: 0), throwsArgumentError);
      expect(() => repo.logCardio(activity: 'Running', minutes: 10, distanceKm: -1),
        throwsArgumentError);
      expect(() => repo.logHiit(name: 'x', durationSec: 0, rounds: 1), throwsArgumentError);

      await repo.logCardio(activity: 'Cycling', minutes: 20, day: today);
      var entries = await repo.watchRecent(today: today).first;
      await repo.deleteLog(entries.single.id);
      entries = await repo.watchRecent(today: today).first;
      expect(entries, isEmpty);
      expect((await db.select(db.cardioLogs).getSingle()).dirty, isTrue);
    });

    test('saved HIIT protocols', () async {
      await repo.saveProtocol(name: ' My 40/20 ', workSec: 40, restSec: 20, rounds: 6);
      var list = await repo.watchProtocols().first;
      expect(list.single.name, 'My 40/20');
      expect((list.single.workSec, list.single.restSec, list.single.rounds), (40, 20, 6));
      expect(() => repo.saveProtocol(name: ' ', workSec: 40, restSec: 20, rounds: 6),
        throwsArgumentError);

      await repo.deleteProtocol(list.single.id);
      list = await repo.watchProtocols().first;
      expect(list, isEmpty);
    });
  });
}
