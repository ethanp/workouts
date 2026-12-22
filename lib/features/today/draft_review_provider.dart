import 'package:collection/collection.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:http/http.dart' as http;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:workouts/features/active_session/active_session_provider.dart';
import 'package:workouts/features/today/session_draft.dart';
import 'package:workouts/features/workout_generation/chosen_place_store.dart';
import 'package:workouts/features/workout_generation/workout_generation_provider.dart';
import 'package:workouts/models/llm_workout_option.dart';
import 'package:workouts/models/today_workout_reference.dart';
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
  final bool isUpdating = false,

  /// One line on why the last update in words failed.
  final String? failure,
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

  Future<void> add(int blockIndex, WorkoutExercise picked) => _editByHand(
    (draft, context) =>
        draft.withAdded(blockIndex, picked, _startingLoad(context, picked)),
  );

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
      if (!await repository.saveTodaysDraft(before)) return;
    } else {
      // Pointing today back at the library template drops the copy.
      await repository.chooseTodaysWorkout(
        before.id,
        request: stored.reference.request,
        reason: stored.reference.reason,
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
    state = DraftReview(templateId: state.templateId, canUndo: state.canUndo);
  }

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
    state = DraftReview(
      templateId: state.templateId,
      canUndo: state.canUndo,
      isUpdating: true,
    );
    try {
      await _queue;
      final stored = await _todaysDraft();
      if (stored == null) throw StateError('There is no draft to change.');
      final context = await _contextFor(stored, words);
      final draft = SessionDraft(stored.template);
      final single = only == null ? null : draft.at(only);
      if (only != null && single == null) {
        throw StateError('That exercise is no longer in the draft.');
      }
      if (!identical(_activeClient, client)) return false;
      var changes = await ref
          .read(llmServiceProvider)
          .reviseSession(
            context: single == null ? context : context.about(single.name),
            draft: single == null
                ? stored.template
                : _onlyExercise(stored.template, only!),
            httpClient: client,
          );
      if (only != null) changes = _aimedAt(draft.rowOf(only), changes);
      await _enqueued(() async {
        if (!identical(_activeClient, client)) return;
        final current = await _todaysDraft();
        if (current?.template != stored.template) {
          throw StateError('The draft changed while updating.');
        }
        // Persisting ends the update.
        final saved = await _persist(
          current!,
          SessionDraft(current.template).revised(
            changes,
            context: single == null ? context : context.about(single.name),
          ),
        );
        if (!saved) throw StateError('The draft can no longer be changed.');
      });
    } catch (error, stackTrace) {
      // Cancelling closes the client, which surfaces here as an error.
      if (!identical(_activeClient, client)) return false;
      _log.error('Draft change failed: $error', null, stackTrace);
      state = DraftReview(
        templateId: state.templateId,
        canUndo: state.canUndo,
        failure: error.asPlainLine('The coach could not make that change.'),
      );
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
        RemoveRow(row: 1) => RemoveRow(row),
        AddRow(:final exercise) => AddRow(row, exercise),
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
    final String savedId;
    if (stored.template.isFromRequest) {
      if (!await repository.saveTodaysDraft(changed.template)) return false;
      savedId = changed.template.id;
    } else {
      final copy = await repository.createTodaysWorkout(
        template: changed.copyForToday(),
        request: stored.reference.request,
        reason: stored.reference.reason,
      );
      savedId = copy.id;
    }
    if (_earlier.lastOrNull?.changedTemplateId != stored.template.id) {
      _earlier.clear();
    }
    _earlier.add(_Earlier(savedId, stored.template));
    // Undo entries follow the plan into its copy.
    for (final (index, earlier) in _earlier.indexed) {
      _earlier[index] = _Earlier(savedId, earlier.template);
    }
    state = DraftReview(
      templateId: savedId,
      marks: changed.marks,
      removed: changed.removed,
      canUndo: true,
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

  /// The session's place: one the words of this change name, else the one
  /// tapped for the request, else one the request named.
  Future<WorkoutContext> _contextFor(_StoredDraft stored, String words) async {
    final request = stored.reference.request;
    final asked = await ref.gatherWorkoutContext(
      SessionRequest(words: request),
    );
    final chosenId = await const ChosenPlaceStore().placeIdFor(request);
    final named = WorkoutContext(
      request: SessionRequest(words: words),
      history: asked.history,
      locations: asked.locations,
    ).location;
    return ref.gatherWorkoutContext(
      SessionRequest(
        words: words.trim(),
        location:
            named ??
            asked.locations.firstWhereOrNull((place) => place.id == chosenId) ??
            asked.location,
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
