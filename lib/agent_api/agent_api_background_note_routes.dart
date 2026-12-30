import 'package:ethan_sync/ethan_sync.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:uuid/uuid.dart';
import 'package:workouts/models/background_note.dart';
import 'package:workouts/services/repositories/background_notes_repository_powersync.dart';

/// Lists, adds, rewrites and archives the notes a workout is planned around.
/// Nothing here deletes one: archiving keeps it out of planning and can be
/// taken back.
class AgentApiBackgroundNoteRoutes({
  required final ProviderContainer container,
}) {
  static const _editable = {'content', 'category', 'isActive'};

  void mount(Router router) {
    router
      ..get('/background-notes', _listNotes)
      ..post('/background-notes', _addNote)
      ..patch('/background-notes/<noteId>', _editNote);
  }

  Future<BackgroundNotesRepositoryPowerSync> _openRepository() async {
    // The repository needs the database, which may still be opening.
    await container.read(powerSyncDatabaseProvider.future);
    return container.read(backgroundNotesRepositoryPowerSyncProvider);
  }

  Future<Response> _listNotes(Request request) async {
    final repository = await _openRepository();
    return jsonOk({'notes': (await repository.fetchNotes()).mapL(_encode)});
  }

  Future<Response> _addNote(Request request) async {
    final Map<String, dynamic> body = await request.readJsonObject();
    final note = BackgroundNote(
      id: const Uuid().v4(),
      content: body.requiredValue('content').text,
      category: body.requiredValue('category').oneOf(NoteCategory.values),
    );
    await (await _openRepository()).saveNote(note);
    return jsonOk({'note': _encode(note)});
  }

  /// Fields left out keep their value, the goal the note belongs to included.
  Future<Response> _editNote(Request request, String noteId) async {
    final Map<String, dynamic> changes = await request.readJsonObject();
    changes.refuseKeysOutside(_editable);
    if (changes.isEmpty) {
      throw ArgumentError('Give at least one of ${_editable.join(', ')}.');
    }
    final repository = await _openRepository();
    final notes = await repository.fetchNotes();
    final matching = notes.where((note) => note.id == noteId);
    if (matching.isEmpty) {
      throw ArgumentError('No background note has the id "$noteId"');
    }
    final stored = matching.single;
    final edited = stored.copyWith(
      content: changes.containsKey('content')
          ? changes.requiredValue('content').text
          : stored.content,
      category: changes.containsKey('category')
          ? changes.requiredValue('category').oneOf(NoteCategory.values)
          : stored.category,
      isActive: changes.optionalValue('isActive')?.flag ?? stored.isActive,
    );
    await repository.saveNote(edited);
    return jsonOk({'note': _encode(edited)});
  }

  Map<String, Object?> _encode(BackgroundNote note) => {
    'id': note.id,
    'category': note.category.name,
    'content': note.content,
    'isActive': note.isActive,
    if (note.goalId != null) 'goalId': note.goalId,
  };
}
