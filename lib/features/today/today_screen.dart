import 'package:ethan_ui/ethan_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/features/today/session_draft.dart';
import 'package:workouts/features/today/exercise_edit_sheet.dart';
import 'package:workouts/features/today/draft_review_provider.dart';
import 'package:workouts/features/today/draft_plan_view.dart';
import 'package:workouts/features/today/draft_change_field.dart';
import 'package:workouts/features/library/exercise_picker_screen.dart';
import 'package:workouts/features/active_session/replace_exercise/replace_exercise_picker_screen.dart';
import 'package:workouts/features/active_session/active_session_provider.dart';
import 'package:workouts/features/body_check_in/body_check_in_sheet.dart';
import 'package:workouts/features/library/locations_provider.dart';
import 'package:workouts/features/settings/settings_gear.dart';
import 'package:workouts/features/today/building_session_view.dart';
import 'package:workouts/features/today/ready_session_cards.dart';
import 'package:workouts/features/today/request_field.dart';
import 'package:workouts/features/today/today_cards.dart';
import 'package:workouts/features/today/today_state.dart';
import 'package:workouts/features/workout_generation/workout_generation_provider.dart';
import 'package:workouts/providers/training_history_provider.dart';
import 'package:workouts/services/context_builder.dart';

/// What should I do now? One typed request becomes one session.
class const TodayScreen({super.key}) extends ConsumerStatefulWidget {
  @override
  ConsumerState<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState() extends ConsumerState<TodayScreen> {
  static const _singleColumnWidth = 560.0;
  static const _twoColumnBreakpoint = 840.0;

  late final TextEditingController _requestController;
  late final AppLifecycleListener _lifecycle;
  final _changeController = TextEditingController();
  String? _locationId;
  String? _readyTemplateId;

  /// The original request is open instead of the draft.
  bool _isStartingOver = false;

  @override
  void initState() {
    super.initState();
    _requestController = TextEditingController(
      text: switch (ref.read(sessionBuildProvider)) {
        SessionBuilding(:final request) ||
        SessionBuildFailed(:final request) => request.words,
        SessionBuildIdle() => '',
      },
    );
    ref.listenManual(
      todayStateProvider,
      (_, next) => _showRequestOfReadySession(next.value),
      fireImmediately: true,
    );
    // The day may have changed while the app was away.
    _lifecycle = AppLifecycleListener(
      onResume: () => ref.invalidate(trainingHistoryProvider),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _requestController.dispose();
    _changeController.dispose();
    super.dispose();
  }

  /// Fills the field with the words of a newly ready session, and empties it
  /// once that session is no longer waiting. Typing is otherwise left alone.
  void _showRequestOfReadySession(TodayState? today) {
    if (today == null) return;
    final ready = today is TodayReady ? today : null;
    if (ready?.template.id == _readyTemplateId) return;
    _readyTemplateId = ready?.template.id;
    _requestController.text = ready?.request ?? '';
    _isStartingOver = false;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: EAppHeader(title: 'Today', actions: const [SettingsGear()]),
      body: SafeArea(
        bottom: false,
        child: ref
            .watch(todayStateProvider)
            .when(
              skipLoadingOnReload: true,
              data: _content,
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => Padding(
                padding: ELayout.pagePadding,
                child: Text('Today could not load: $error', style: EText.error),
              ),
            ),
      ),
    );
  }

  Widget _content(TodayState today) {
    final build = ref.watch(sessionBuildProvider);
    if (today is TodayReady && build is! SessionBuilding && !_isStartingOver) {
      return _draftReview(today);
    }
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: ELayout.pagePadding.plusBottomInset(context),
      children: [_narrow(_column(_cards(today, build)))],
    );
  }

  Widget _narrow(Widget child) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: _singleColumnWidth),
      child: child,
    ),
  );

  Widget _column(List<Widget> cards) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: ELayout.spaceMd,
    children: cards,
  );

  List<Widget> _cards(TodayState today, SessionBuild build) {
    if (build case SessionBuilding(:final request)) {
      return [
        BuildingSessionView(
          words: request.words,
          onCancelled: ref.read(sessionBuildProvider.notifier).cancel,
        ),
      ];
    }
    return switch (today) {
      TodayInProgress() => [
        ResumeSessionCard(
          today: today,
          onResumed: () => ref
              .read(activeSessionProvider.notifier)
              .resumeExisting(today.session),
        ),
        _botheringEntry(today),
      ],
      TodayReady() => [
        _requestField(build, RequestPrompt.startOver),
        TextButton(
          onPressed: () => setState(() => _isStartingOver = false),
          child: const Text('Back to draft'),
        ),
      ],
      TodayOpen(finishedToday: true) => [
        const DoneForTodayCard(),
        _requestField(build, RequestPrompt.somethingElse),
        _botheringEntry(today),
      ],
      TodayOpen() => [
        if (today.history.returnAfterGap case final gap?) WelcomeBack(gap),
        _requestField(build, RequestPrompt.firstOfTheDay),
        ZoneTwoCard(today.history.zoneTwoThisWeek),
        _botheringEntry(today),
      ],
    };
  }

  /// The plan and the means to change it. Start stays on screen.
  Widget _draftReview(TodayReady today) {
    final stored = ref.watch(draftReviewProvider);
    // Marks and undo belong to one plan.
    final review = stored.templateId == today.template.id
        ? stored
        : DraftReview(isUpdating: stored.isUpdating, failure: stored.failure);
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < _twoColumnBreakpoint) {
          return Column(
            children: [
              Expanded(
                child: _scrolling([
                  ReadySessionSummary(today),
                  ?_changesLine(review),
                  _plan(today, review),
                  ..._changeControls(today, review),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  ELayout.spaceLg,
                  ELayout.spaceSm,
                  ELayout.spaceLg,
                  ELayout.spaceSm,
                ).plusBottomInset(context),
                child: _narrow(
                  SizedBox(width: double.infinity, child: _startButton(today)),
                ),
              ),
            ],
          );
        }
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: ELayout.contentMaxWidth,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _scrolling([
                    ReadySessionSummary(today),
                    _startButton(today),
                    ..._changeControls(today, review),
                  ]),
                ),
                Expanded(
                  child: _scrolling([
                    ?_changesLine(review),
                    _plan(today, review),
                  ]),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _scrolling(List<Widget> children) => ListView(
    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
    padding: ELayout.pagePadding,
    children: [_narrow(_column(children))],
  );

  Widget _startButton(TodayReady today) => FilledButton.icon(
    onPressed: () {
      ref.read(draftReviewProvider.notifier).finishReview();
      ref.read(activeSessionProvider.notifier).start(today.template.id);
    },
    icon: const Icon(Icons.play_arrow),
    label: const Text('Start'),
  );

  Widget _plan(TodayReady today, DraftReview review) {
    final canChange = !review.isUpdating;
    return DraftPlanView(
      today: today,
      marks: review.marks,
      onExerciseSelected: canChange
          ? (position) => _editExercise(today, position)
          : null,
      onExerciseAdded: canChange
          ? (blockIndex) => _addExercise(today, blockIndex)
          : null,
    );
  }

  Widget? _changesLine(DraftReview review) {
    if (review.removed.isEmpty && !review.canUndo) return null;
    return Row(
      children: [
        Expanded(
          child: Text(
            review.removed.isNotEmpty
                ? 'Removed: ${review.removed.join(', ')}'
                : review.marks.isNotEmpty
                ? 'Changes are marked below'
                : 'Draft changed',
            style: EText.body.small,
          ),
        ),
        if (review.canUndo)
          TextButton.icon(
            onPressed: review.isUpdating
                ? null
                : ref.read(draftReviewProvider.notifier).undo,
            icon: const Icon(Icons.undo, size: 16),
            label: const Text('Undo'),
          ),
      ],
    );
  }

  List<Widget> _changeControls(TodayReady today, DraftReview review) => [
    DraftChangeField(
      controller: _changeController,
      isUpdating: review.isUpdating,
      failureMessage: review.failure,
      onSubmitted: _changeDraft,
      onCancelled: ref.read(draftReviewProvider.notifier).cancelUpdate,
    ),
    TextButton(
      onPressed: () {
        ref.read(draftReviewProvider.notifier).cancelUpdate();
        _changeController.clear();
        setState(() => _isStartingOver = true);
      },
      child: const Text('Start over'),
    ),
    // Only a standing complaint bears on the plan in hand.
    if (today.history.checkIns.lastOrNull?.complaints.isNotEmpty ?? false)
      _botheringEntry(today),
  ];

  Future<void> _changeDraft() async {
    final words = _changeController.text.trim();
    if (words.isEmpty) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final changed = await ref.read(draftReviewProvider.notifier).rewrite(words);
    if (changed && mounted) _changeController.clear();
  }

  Future<void> _editExercise(TodayReady today, DraftPosition position) async {
    final draft = SessionDraft(today.template);
    final exercise = draft.at(position);
    if (exercise == null) return;
    final row = draft.rowOf(position);
    final edit = await showModalBottomSheet<ExerciseEdit>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: _singleColumnWidth),
      builder: (_) => ExerciseEditSheet(
        exercise: exercise,
        lift: today.mainLifts
            .where((lift) => lift.exerciseName == exercise.name)
            .firstOrNull,
        canMoveUp: row > 1,
        canMoveDown: row < draft.exerciseCount,
        canRemove: draft.exerciseCount > 1,
      ),
    );
    if (edit == null || !mounted) return;
    final review = ref.read(draftReviewProvider.notifier);
    final name = exercise.name;
    switch (edit) {
      case NumbersChosen(:final numbers):
        await review.setNumbers(position, name, numbers);
      case MoveAsked(:final up):
        await review.move(position, name, up: up);
      case RemovalAsked():
        await review.remove(position, name);
      case ChangeSaid(:final words):
        final changed = await review.rewriteExercise(position, words);
        // The sheet is gone, so failed words go to the box, naming the
        // exercise for a second try.
        if (!changed && mounted) _changeController.text = '$name: $words';
      case SwapAsked():
        final picked = await Navigator.of(context).push<WorkoutExercise>(
          MaterialPageRoute(
            builder: (_) => ReplaceExercisePickerScreen(
              originalExercise: exercise,
              excludeIds: {
                for (final other
                    in today.template.blocks[position.block].exercises)
                  other.id,
              },
            ),
          ),
        );
        if (picked != null) await review.swap(position, name, picked);
    }
  }

  Future<void> _addExercise(TodayReady today, int blockIndex) async {
    final picked = await Navigator.of(context).push<WorkoutExercise>(
      MaterialPageRoute(
        builder: (_) => ExercisePickerScreen(
          excludeIds: {
            for (final other in today.template.blocks[blockIndex].exercises)
              other.id,
          },
        ),
      ),
    );
    if (picked != null) {
      await ref.read(draftReviewProvider.notifier).add(blockIndex, picked);
    }
  }

  Widget _requestField(SessionBuild build, RequestPrompt prompt) {
    return RequestField(
      prompt: prompt,
      controller: _requestController,
      locations: ref.watch(locationsProvider).value ?? const [],
      selectedLocationId: _locationId,
      onLocationSelected: (locationId) =>
          setState(() => _locationId = locationId),
      onSubmitted: _buildSession,
      failureMessage: build is SessionBuildFailed ? build.message : null,
    );
  }

  Widget _botheringEntry(TodayState today) => BotheringEntry(
    history: today.history,
    onActivated: () => BodyCheckInSheet.show(context),
  );

  void _buildSession() {
    FocusManager.instance.primaryFocus?.unfocus();
    ref
        .read(sessionBuildProvider.notifier)
        .submit(
          SessionRequest(
            words: _requestController.text.trim(),
            location: ref
                .read(locationsProvider)
                .value
                ?.where((location) => location.id == _locationId)
                .firstOrNull,
          ),
        );
  }
}
