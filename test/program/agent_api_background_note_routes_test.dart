import 'dart:convert';
import 'dart:io';

import 'package:ethan_sync/ethan_sync.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync/powersync.dart' show PowerSyncDatabase;
import 'package:powersync/sqlite_async.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:workouts/agent_api/agent_api_background_note_routes.dart';
import 'package:workouts/models/background_note.dart';
import 'package:workouts/services/powersync/powersync_schema.dart';
import 'package:workouts/services/repositories/background_notes_repository_powersync.dart';

class _OpenDatabase() extends Fake implements PowerSyncDatabase;

void main() {
  late Directory emptySnapshot;
  late SqliteDatabase database;
  late BackgroundNotesRepositoryPowerSync repository;
  late Router router;

  setUp(() async {
    emptySnapshot = await Directory.systemTemp.createTemp('notes_test');
    database = await RealDataSnapshot(emptySnapshot).openWith(schema);
    repository = BackgroundNotesRepositoryPowerSync(database);
    final container = ProviderContainer(
      overrides: [
        powerSyncDatabaseProvider.overrideWith((ref) async => _OpenDatabase()),
        backgroundNotesRepositoryPowerSyncProvider.overrideWithValue(
          repository,
        ),
      ],
    );
    addTearDown(container.dispose);
    router = Router();
    AgentApiBackgroundNoteRoutes(container: container).mount(router);
  });

  tearDown(() async {
    await database.close();
    await emptySnapshot.delete(recursive: true);
  });

  Future<Map<String, dynamic>> send(
    String method,
    String path, [
    Object? body,
  ]) async {
    final Response response = await router.call(
      Request(
        method,
        Uri.parse('http://localhost$path'),
        body: body == null ? null : jsonEncode(body),
      ),
    );
    return jsonDecode(await response.readAsString()) as Map<String, dynamic>;
  }

  const goalNote = BackgroundNote(
    id: 'made-up',
    goalId: 'made-up-goal',
    content: 'No made-up handstands',
    category: NoteCategory.avoid,
  );

  test('an added note is stored active under its category', () async {
    await send('POST', '/background-notes', {
      'content': ' Prefers made-up lifts ',
      'category': 'injuryHistory',
    });
    final stored = (await repository.fetchNotes()).single;
    expect(stored.content, 'Prefers made-up lifts');
    expect(stored.category, NoteCategory.injuryHistory);
    expect(stored.isActive, isTrue);
  });

  test('archiving keeps the words and the goal', () async {
    await repository.saveNote(goalNote);
    await send('PATCH', '/background-notes/made-up', {'isActive': false});
    final stored = (await repository.fetchNotes()).single;
    expect(stored.isActive, isFalse);
    expect(stored.content, goalNote.content);
    expect(stored.goalId, 'made-up-goal');
    final listed = (await send('GET', '/background-notes'))['notes'] as List;
    expect((listed.single as Map)['isActive'], isFalse);
  });

  test('a bad edit is refused and changes nothing', () async {
    await repository.saveNote(goalNote);
    for (final changes in [
      <String, Object?>{},
      {'content': '  '},
      {'content': 'Fine', 'category': 'made-up'},
      {'isActive': 'no'},
      {'goalId': 'other'},
    ]) {
      await expectLater(
        send('PATCH', '/background-notes/made-up', changes),
        throwsArgumentError,
        reason: '$changes',
      );
    }
    await expectLater(
      send('PATCH', '/background-notes/unknown', {'content': 'Fine'}),
      throwsArgumentError,
    );
    final stored = (await repository.fetchNotes()).single;
    expect(stored.content, goalNote.content);
    expect(stored.category, goalNote.category);
    expect(stored.isActive, isTrue);
  });
}
