import 'dart:async';

import 'package:ethan_sync/ethan_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:powersync/powersync.dart';
import 'package:workouts/features/active_session/active_session_provider.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/workout_block.dart';
import 'package:workouts/providers/watch_connectivity_provider.dart';
import 'package:workouts/services/repositories/session/session_repository_powersync.dart';

class _Database() extends Fake implements PowerSyncDatabase;

class _SessionRepository() extends Mock implements SessionRepositoryPowerSync;

void main() {
  test(
    'updates the open workout as remote set logs arrive or disappear',
    () async {
      final updates = StreamController<Session>();
      addTearDown(updates.close);
      final original = Session(
        id: 'session',
        templateId: 'template',
        startedAt: DateTime.utc(2026, 12, 19),
        blocks: const [
          SessionBlock(
            id: 'block',
            sessionId: 'session',
            type: WorkoutBlockType.mobility,
            blockIndex: 0,
            exercises: [],
            logs: [],
            targetDuration: Duration(minutes: 2),
          ),
        ],
      );
      final repository = _SessionRepository();
      when(repository.fetchResumableSession).thenAnswer((_) async => original);
      when(repository.watchForSessionChanges)
          .thenAnswer((_) => const Stream.empty());
      when(() => repository.watchSessionById(original.id))
          .thenAnswer((_) => updates.stream);

      final container = ProviderContainer.test(
        overrides: [
          powerSyncDatabaseProvider.overrideWith((_) async => _Database()),
          sessionRepositoryPowerSyncProvider.overrideWithValue(repository),
          watchCommandStreamProvider.overrideWith((_) => const Stream.empty()),
        ],
      );
      final listener = container.listen(activeSessionProvider, (_, _) {});
      expect(await container.read(activeSessionProvider.future), original);

      const log = SessionSetLog(
        id: 'set',
        sessionBlockId: 'block',
        exerciseId: 'exercise',
        setIndex: 0,
        reps: 5,
      );
      updates.add(
        original.copyWith(
          blocks: [
            original.blocks.single.copyWith(logs: [log]),
          ],
        ),
      );
      await container.pump();
      expect(listener.read().requireValue?.blocks.single.logs, [log]);

      updates.add(original);
      await container.pump();
      expect(listener.read().requireValue?.blocks.single.logs, isEmpty);
    },
  );

  test('a session that syncs here after launch becomes active, and one '
      'already active is not replaced', () async {
    final sessionChanges = StreamController<void>();
    addTearDown(sessionChanges.close);
    Session startedAtHour(String id, int hour) => Session(
      id: id,
      templateId: 'template',
      startedAt: DateTime.utc(2026, 12, 19, hour),
      blocks: const [],
    );
    final repository = _SessionRepository();
    when(repository.fetchResumableSession).thenAnswer((_) async => null);
    when(repository.watchForSessionChanges)
        .thenAnswer((_) => sessionChanges.stream);
    when(repository.fetchOpenSession).thenAnswer((_) async => null);
    when(() => repository.watchSessionById(any()))
        .thenAnswer((_) => const Stream.empty());

    final container = ProviderContainer.test(
      overrides: [
        powerSyncDatabaseProvider.overrideWith((_) async => _Database()),
        sessionRepositoryPowerSyncProvider.overrideWithValue(repository),
        watchCommandStreamProvider.overrideWith((_) => const Stream.empty()),
      ],
    );
    final listener = container.listen(activeSessionProvider, (_, _) {});
    expect(await container.read(activeSessionProvider.future), isNull);

    Future<String?> activeAfterSyncing(Session? open) async {
      when(repository.fetchOpenSession).thenAnswer((_) async => open);
      sessionChanges.add(null);
      await pumpEventQueue();
      return listener.read().requireValue?.id;
    }

    expect(await activeAfterSyncing(null), isNull);
    expect(await activeAfterSyncing(startedAtHour('phone', 9)), 'phone');
    expect(await activeAfterSyncing(startedAtHour('later', 10)), 'phone');
  });
}
