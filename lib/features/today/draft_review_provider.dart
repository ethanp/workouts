import 'package:clock/clock.dart';
import 'package:collection/collection.dart';
import 'package:ethan_sync/ethan_sync.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:http/http.dart' as http;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:workouts/features/active_session/active_session_provider.dart';
import 'package:workouts/features/today/draft_update.dart';
import 'package:workouts/features/today/session_draft.dart';
import 'package:workouts/features/workout_generation/chosen_place_store.dart';
import 'package:workouts/features/workout_generation/workout_generation_provider.dart';
import 'package:workouts/providers/exercise_cues_provider.dart';
import 'package:workouts/models/llm_workout_option.dart';
import 'package:workouts/models/today_workout_reference.dart';
import 'package:workouts/models/training_location.dart';
import 'package:workouts/models/weight.dart';
import 'package:workouts/models/workout_block.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/models/workout_template.dart';
import 'package:workouts/services/context_builder.dart';
import 'package:workouts/services/llm/llm_service.dart';
import 'package:workouts/services/repositories/templates/template_repository_powersync.dart';

part 'draft_review_provider.g.dart';

const _log = ELogger('DraftReview');

/// What the review of today's draft shows beside the plan itself.
class const DraftReview({
  /// The template [marks], [removed] and [canUndo] are about.
  final String? templateId,
  final Map<DraftPosition, DraftMark> marks = const {},
  final List<String> removed = const [],
  final bool canUndo = false,

  /// The coach's new sentence on why the plan fits, when the last change
  /// brought one.
  final String? reason,

  /// The last change as it was saved, for showing it until today's plan has
  /// been read back from the database.
  final SavedChange? justSaved,

  /// The change in words under way; null when there is none.
  final DraftUpdate? update,

  /// The last change in words, when it was not made and not dismissed.
  final DraftUpdateFailure? failure,
}) {
  bool get isUpdating => update != null;

  /// The same review of the same plan, with an update under way, one that
  /// failed, or neither.
  DraftReview _with({DraftUpdate? update, DraftUpdateFailure? failure}) =>
      DraftReview(
        templateId: templateId,
        marks: marks,
        removed: removed,
        canUndo: canUndo,
        reason: reason,
        justSaved: justSaved,
        update: update,
        failure: failure,
      );
}

/// Today's plan just before and just after a change.
class const SavedChange({
  required final WorkoutTemplate before,
  required final WorkoutTemplate after,
});

/// Today's stored draft and the request behind it.
class const _StoredDraft(
  final TodayWorkoutReference reference,
  final WorkoutTemplate template,
);

/// A plan as it was before a change that left today at [changedTemplateId].
class const _Earlier(
  final String changedTemplateId,
  final WorkoutTemplate template,
  final String reason,
);

/// Changes today's draft, by hand or in words, and remembers how to undo it.
/// Changes are applied one after another, each to what is stored by then.
@Riverpod(keepAlive: true)
class DraftReviewNotifier() extends _$DraftReviewNotifier {
  final List<_Earlier> _earlier = [];
  Future<void> _queue = Future.value();
  http.Client? _activeClient;

  @override
  DraftReview build() => const DraftReview();

  Future<void> setNumbers(
    DraftPosition position,
    String exerciseName,
    ExerciseNumbers numbers,
  ) => _editByHand(
    (draft, _) => draft.withNumbers(position, numbers),
    at: position,
    expecting: exerciseName,
  );

  Future<void> move(
    DraftPosition position,
    String exerciseName, {
    required bool up,
  }) => _editByHand(
    (draft, _) => draft.moved(position, up: up),
    at: position,
    expecting: exerciseName,
  );

  Future<void> remove(DraftPosition position, String exerciseName) =>
      _editByHand(
        (draft, _) => draft.without(position),
        at: position,
        expecting: exerciseName,
      );

  /// Adds [picked] planned as it was last time, at today's starting load.
  Future<void> add(int blockIndex, WorkoutExercise picked) async {
    final planned =
        await ref.read(libraryExerciseStoreProvider)?.withUsualSets(picked) ??
        picked;
    await _editByHand(
      (draft, context) =>
          draft.withAdded(blockIndex, planned, _startingLoad(context, picked)),
    );
  }

  Future<void> swap(
    DraftPosition position,
    String exerciseName,
    WorkoutExercise picked,
  ) => _editByHand(
    (draft, context) =>
        draft.swapped(position, picked, _startingLoad(context, picked)),
    at: position,
    expecting: exerciseName,
  );

  Future<void> undo() => _enqueued(() async {
    if (state.isUpdating) return;
    final stored = await _todaysDraft();
    final earlier = _earlier.lastOrNull;
    if (stored == null || earlier?.changedTemplateId != stored.template.id) {
      _earlier.clear();
      state = const DraftReview();
      return;
    }
    final repository = ref.read(templateRepositoryPowerSyncProvider);
    final before = earlier!.template;
    if (before.isFromRequest) {
      if (!await repository.saveTodaysDraft(before, reason: earlier.reason)) {
        return;
      }
    } else {
      // Pointing today back at the library template drops the copy.
      await repository.chooseTodaysWorkout(
        before.id,
        request: stored.reference.request,
        reason: earlier.reason,
      );
    }
    _earlier.removeLast();
    state = DraftReview(
      templateId: before.id,
      canUndo: _earlier.lastOrNull?.changedTemplateId == before.id,
    );
  });

  /// Changes the whole draft as [words] ask.
  /// True when the change was made; false leaves the draft as it was.
  Future<bool> rewrite(String words) => _rewrite(words, only: null);

  /// Changes the one exercise at [position] as [words] ask.
  Future<bool> rewriteExercise(DraftPosition position, String words) =>
      _rewrite(words, only: position);

  void cancelUpdate() {
    _activeClient?.close();
    _activeClient = null;
    state = state._with();
  }

  void dismissFailure() => state = state._with(update: state.update);

  /// Called when the session starts: nothing is left to review.
  void finishReview() {
    cancelUpdate();
    _earlier.clear();
    state = const DraftReview();
  }

  Future<bool> _rewrite(String words, {required DraftPosition? only}) async {
    if (words.trim().isEmpty || state.isUpdating) return false;
    final client = http.Client();
    _activeClient = client;
    var update = DraftUpdate(words: words.trim(), startedAt: clock.now());
    state = state._with(update: update);
    List<TrainingLocation> places = const [];
    try {
      await _queue;
      final stored = await _todaysDraft();
      if (stored == null) throw StateError('There is no draft to change.');
      final context = await _contextFor(stored, words);
      places = context.places;
      final draft = SessionDraft(stored.template);
      final single = only == null ? null : draft.at(only);
      if (only != null && single == null) {
        throw StateError('That exercise is no longer in the draft.');
      }
      if (!identical(_activeClient, client)) return false;
      if (single != null) {
        update = DraftUpdate(
          words: '${single.name}: ${update.words}',
          startedAt: update.startedAt,
        );
        state = state._with(update: update);
      }
      final about = single == null ? context : context.about(single.name);

      Future<SessionDraft> coachsChange({String? rejection}) async {
        final replies = ref
            .read(llmServiceProvider)
            .reviseSession(
              context: about,
              draft: single == null
                  ? stored.template
                  : _onlyExercise(stored.template, only!),
              httpClient: client,
              rejection: rejection,
            );
        SessionDraft? preview;
        await for (final reply in replies) {
          if (!identical(_activeClient, client)) {
            throw StateError('The change was cancelled.');
          }
          final changes = only == null
              ? reply.changes
              : _aimedAt(draft.rowOf(only), reply.changes);
          final int? row = only == null || reply.rowUnderway == null
              ? reply.rowUnderway
              : draft.rowOf(only);
          try {
            preview = draft.revised(changes, context: about);
          } on LlmException {
            // Half an answer may not stand on its own yet; a whole one must.
            if (reply.isComplete) rethrow;
          }
          state = state._with(
            update: DraftUpdate(
              words: update.words,
              startedAt: update.startedAt,
              isSecondTry: rejection != null,
              step: reply.isComplete
                  ? DraftUpdateStep.checking
                  : DraftUpdateStep.changing,
              preview: preview,
              positionUnderway: row == null
                  ? null
                  : (preview ?? draft).positionOfRow(row),
            ),
          );
          if (reply.isComplete) return preview!;
        }
        throw LlmException('The reply ended early.');
      }

      SessionDraft changed;
      try {
        changed = await coachsChange();
      } on LlmException catch (unusable) {
        if (unusable is LlmRequestException) rethrow;
        if (!identical(_activeClient, client)) return false;
        // Told what was wrong, the coach nearly always gets it right.
        _log.warn('Asking for the change again: $unusable');
        state = state._with(
          update: DraftUpdate(
            words: update.words,
            startedAt: update.startedAt,
            isSecondTry: true,
          ),
        );
        changed = await coachsChange(rejection: unusable.message);
      }
      await _enqueued(() async {
        if (!identical(_activeClient, client)) return;
        final current = await _todaysDraft();
        if (current?.template != stored.template) {
          throw StateError('The draft changed while updating.');
        }
        // Persisting ends the update.
        final saved = await _persist(current!, changed);
        if (!saved) throw StateError('The draft can no longer be changed.');
      });
    } catch (error, stackTrace) {
      // Cancelling closes the client, which surfaces here as an error.
      if (!identical(_activeClient, client)) return false;
      _log.error(
        'Draft change "${update.words}" failed, places '
        '${places.map((place) => place.name).toList()}: $error',
        null,
        stackTrace,
      );
      error.offerReport('Coach change', stackTrace);
      state = state._with(
        failure: DraftUpdateFailure(
          words: update.words,
          message: error.asPlainLine('The coach could not make that change.'),
        ),
      );
    } finally {
      client.close();
    }
    if (!identical(_activeClient, client)) return false;
    _activeClient = null;
    return state.failure == null;
  }

  /// The one change the reply made to the only row it was shown, moved to
  /// [row] of the whole draft.
  List<DraftChange> _aimedAt(int row, List<DraftChange> changes) => [
    for (final change in changes)
      ?switch (change) {
        ReplaceRow(row: 1, :final exercise) => ReplaceRow(row, exercise),
        AdjustRow(row: 1, :final patch) => AdjustRow(row, patch),
        RemoveRow(row: 1) => RemoveRow(row),
        AddRow(:final exercise, :final newBlock) => AddRow(
          row,
          exercise,
          newBlock: newBlock,
        ),
        MoveRow(row: 1, :final newBlock?) => MoveRow(
          row,
          row,
          newBlock: newBlock,
        ),
        _ => null,
      },
  ];

  WorkoutTemplate _onlyExercise(
    WorkoutTemplate template,
    DraftPosition position,
  ) {
    final WorkoutBlock block = template.blocks[position.block];
    return template.copyWith(
      blocks: [
        block.copyWith(exercises: [block.exercises[position.exercise]]),
      ],
    );
  }

  /// Ignored while an update in words is running, and when [at] no longer
  /// holds the exercise the person was looking at.
  Future<void> _editByHand(
    SessionDraft Function(SessionDraft, WorkoutContext) change, {
    DraftPosition? at,
    String? expecting,
  }) => _enqueued(() async {
    if (state.isUpdating) return;
    final stored = await _todaysDraft();
    if (stored == null) return;
    final draft = SessionDraft(stored.template);
    if (at != null && draft.at(at)?.name != expecting) return;
    final changed = change(draft, await _contextFor(stored, ''));
    if (identical(changed, draft)) return;
    await _persist(stored, changed);
  });

  /// False when the plan has been started or is no longer today's.
  Future<bool> _persist(_StoredDraft stored, SessionDraft changed) async {
    // A started session is no longer a draft.
    if (ref.read(activeSessionProvider).value != null) return false;
    final repository = ref.read(templateRepositoryPowerSyncProvider);
    final reason = changed.reason ?? stored.reference.reason;
    final WorkoutTemplate saved;
    if (stored.template.isFromRequest) {
      if (!await repository.saveTodaysDraft(changed.template, reason: reason)) {
        return false;
      }
      saved = changed.template;
    } else {
      saved = await repository.createTodaysWorkout(
        template: changed.copyForToday(),
        request: stored.reference.request,
        reason: reason,
      );
    }
    if (_earlier.lastOrNull?.changedTemplateId != stored.template.id) {
      _earlier.clear();
    }
    _earlier.add(_Earlier(saved.id, stored.template, stored.reference.reason));
    // Undo entries follow the plan into its copy.
    for (final (index, earlier) in _earlier.indexed) {
      _earlier[index] = _Earlier(saved.id, earlier.template, earlier.reason);
    }
    state = DraftReview(
      templateId: saved.id,
      marks: changed.marks,
      removed: changed.removed,
      canUndo: true,
      reason: changed.reason,
      justSaved: SavedChange(before: stored.template, after: saved),
    );
    return true;
  }

  Future<_StoredDraft?> _todaysDraft() async {
    final repository = ref.read(templateRepositoryPowerSyncProvider);
    final reference = await repository.fetchTodaysWorkout();
    if (reference == null || !reference.isForToday) return null;
    final template = (await repository.fetchTemplates()).firstWhereOrNull(
      (stored) => stored.id == reference.templateId,
    );
    return template == null ? null : _StoredDraft(reference, template);
  }

  /// The session's places: those the words of this change name, unless they
  /// are all ones the session already goes to; else the request's.
  Future<WorkoutContext> _contextFor(_StoredDraft stored, String words) async {
    final request = stored.reference.request;
    final chosenId = await const ChosenPlaceStore().placeIdFor(request);
    final asked = await ref.gatherWorkoutContext(
      SessionRequest(words: request),
    );
    final askedPlaces = WorkoutContext(
      request: SessionRequest(
        words: request,
        location: asked.locations.firstWhereOrNull(
          (place) => place.id == chosenId,
        ),
      ),
      history: asked.history,
      locations: asked.locations,
    ).places;
    final changePlaces = WorkoutContext(
      request: SessionRequest(words: words),
      history: asked.history,
      locations: asked.locations,
    ).places;
    final bool movesElsewhere = changePlaces.any(
      (place) => !askedPlaces.contains(place),
    );
    return ref.gatherWorkoutContext(
      SessionRequest(
        words: words.trim(),
        settledPlaces: movesElsewhere ? changePlaces : askedPlaces,
      ),
    );
  }

  /// The load a hand-picked exercise starts at; null when it takes none.
  Weight? _startingLoad(WorkoutContext context, WorkoutExercise picked) =>
      context.startingLoadFor(
        LlmExercise(
          name: picked.name,
          prescription: '',
          trainingKind: picked.trainingKind,
        ),
      );

  Future<void> _enqueued(Future<void> Function() change) {
    final next = _queue.then((_) => change());
    _queue = next.onError((error, stackTrace) {
      _log.error('Draft edit failed: $error', null, stackTrace);
    });
    return next;
  }
}
