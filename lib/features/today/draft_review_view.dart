import 'package:ethan_ui/ethan_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/features/active_session/active_session_provider.dart';
import 'package:workouts/features/active_session/replace_exercise/replace_exercise_picker_screen.dart';
import 'package:workouts/features/body_check_in/body_check_in_sheet.dart';
import 'package:workouts/features/library/exercise_picker_screen.dart';
import 'package:workouts/features/running/run_plan_provider.dart';
import 'package:workouts/features/today/draft_change_sheet.dart';
import 'package:workouts/features/today/draft_plan_view.dart';
import 'package:workouts/features/today/draft_review_provider.dart';
import 'package:workouts/features/today/draft_update.dart';
import 'package:workouts/features/today/draft_update_progress.dart';
import 'package:workouts/features/today/exercise_edit_sheet.dart';
import 'package:workouts/features/today/ready_session_cards.dart';
import 'package:workouts/features/today/run_plan_card.dart';
import 'package:workouts/features/today/session_draft.dart';
import 'package:workouts/features/today/today_cards.dart';
import 'package:workouts/features/today/today_state.dart';
import 'package:workouts/models/workout_exercise.dart';

/// Today's plan, the means to change it, and Start, which stays on screen.
class const DraftReviewView(final TodayReady today)
    extends ConsumerStatefulWidget {
  @override
  ConsumerState<DraftReviewView> createState() => _DraftReviewViewState();
}

class _DraftReviewViewState() extends ConsumerState<DraftReviewView> {
  static const _singleColumnWidth = 560.0;
  static const _twoColumnBreakpoint = 840.0;

  /// Outlives the sheet, so closing it keeps what was typed.
  final _changeController = TextEditingController();

  @override
  void dispose() {
    _changeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(
      draftReviewProvider.select((review) => review.failure),
      (_, failure) => _offerAnotherTry(failure),
    );
    final DraftReview stored = ref.watch(draftReviewProvider);
    final TodayReady shown = _planToShow(stored);
    // Marks and undo belong to one plan.
    final review = stored.templateId == shown.template.id
        ? stored
        : DraftReview(update: stored.update, failure: stored.failure);
    return LayoutBuilder(
      builder: (context, constraints) =>
          constraints.maxWidth < _twoColumnBreakpoint
          ? _planAboveDock(shown, review)
          : _planBesideControls(shown, review),
    );
  }

  /// The changes that have arrived so far, or the plan as it is stored. Right
  /// after a save the stored plan is still the old one for a moment.
  TodayReady _planToShow(DraftReview review) {
    if (review.update?.preview case final preview?) {
      return widget.today.showing(preview.template, reason: preview.reason);
    }
    if (review.justSaved case final saved?
        when !review.isUpdating && widget.today.template == saved.before) {
      return widget.today.showing(saved.after, reason: review.reason);
    }
    return widget.today;
  }

  /// Absent until the first answer about today's run is in.
  Widget? _runCard() => switch (ref.watch(runPlanProvider).value) {
    final plan? => RunPlanCard(plan),
    null => null,
  };

  Widget _planAboveDock(TodayReady shown, DraftReview review) => Column(
    children: [
      Expanded(
        child: _scrolling([
          ..._summary(shown, review),
          _plan(shown, review),
          ?_runCard(),
          ?_botheringEntry(shown),
        ]),
      ),
      Container(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: EColors.border)),
        ),
        padding: const EdgeInsets.fromLTRB(
          ELayout.spaceLg,
          ELayout.spaceMd,
          ELayout.spaceLg,
          ELayout.spaceMd,
        ).plusBottomInset(context),
        child: _narrow(
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            alignment: Alignment.topCenter,
            child: _controls(shown, review),
          ),
        ),
      ),
    ],
  );

  Widget _planBesideControls(TodayReady shown, DraftReview review) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: ELayout.contentMaxWidth),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: _scrolling([
              ..._summary(shown, review),
              _controls(shown, review),
              ?_runCard(),
              ?_botheringEntry(shown),
            ]),
          ),
          Expanded(child: _scrolling([_plan(shown, review)])),
        ],
      ),
    ),
  );

  Widget _scrolling(List<Widget> children) => EPageList(
    children: [
      _narrow(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: ELayout.spaceMd,
          children: children,
        ),
      ),
    ],
  );

  Widget _narrow(Widget child) => Center(
    heightFactor: 1,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: _singleColumnWidth),
      child: child,
    ),
  );

  List<Widget> _summary(TodayReady shown, DraftReview review) {
    final hasChanged =
        !review.isUpdating && (review.removed.isNotEmpty || review.canUndo);
    return [
      ReadySessionSummary(
        shown,
        // The strip says it, beside the changes it explains.
        showsReason: !hasChanged || review.reason == null,
      ),
      if (hasChanged) _lastChange(review),
    ];
  }

  Widget _lastChange(DraftReview review) => Container(
    padding: const EdgeInsets.only(
      left: ELayout.spaceMd,
      top: ELayout.spaceSm,
      bottom: ELayout.spaceSm,
    ),
    decoration: const BoxDecoration(
      color: EColors.accentSoft,
      borderRadius: ELayout.borderRadiusMd,
    ),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (review.reason case final reason?)
                Text(reason, style: EText.body.small),
              if (review.removed.isNotEmpty)
                Text(
                  'Removed: ${review.removed.join(', ')}',
                  style: EText.body.small,
                ),
              if (review.reason == null && review.removed.isEmpty)
                Text(
                  review.marks.isEmpty
                      ? 'Plan changed'
                      : 'Changes are marked below',
                  style: EText.body.small,
                ),
            ],
          ),
        ),
        if (review.canUndo)
          TextButton.icon(
            onPressed: ref.read(draftReviewProvider.notifier).undo,
            icon: const Icon(Icons.undo, size: 16),
            label: const Text('Undo'),
          ),
      ],
    ),
  );

  Widget _plan(TodayReady shown, DraftReview review) {
    final DraftUpdate? update = review.update;
    return DraftPlanView(
      today: shown,
      marks: update == null ? review.marks : update.preview?.marks ?? const {},
      update: update,
      onExerciseSelected: (position) => _editExercise(shown, position),
      onExerciseAdded: (blockIndex) => _addExercise(shown, blockIndex),
    );
  }

  /// Change and Start, or the change under way in their place.
  Widget _controls(TodayReady shown, DraftReview review) {
    if (review.update case final update?) {
      return DraftUpdateProgress(
        update: update,
        onCancelled: ref.read(draftReviewProvider.notifier).cancelUpdate,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: ELayout.spaceSm,
      children: [
        if (review.failure case final failure?)
          DraftFailureLine(failure.message),
        Row(
          spacing: ELayout.spaceSm,
          children: [
            Expanded(
              flex: 2,
              child: OutlinedButton.icon(
                onPressed: _askForChange,
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('Change'),
              ),
            ),
            Expanded(
              flex: 3,
              child: FilledButton.icon(
                onPressed: () => _start(shown),
                icon: const Icon(Icons.play_arrow),
                label: const Text('Start'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  void _start(TodayReady shown) {
    ref.read(draftReviewProvider.notifier).finishReview();
    ref.read(activeSessionProvider.notifier).start(shown.template.id);
  }

  /// Only a standing complaint bears on the plan in hand.
  Widget? _botheringEntry(TodayReady shown) =>
      shown.history.checkIns.lastOrNull?.complaints.isNotEmpty ?? false
      ? BotheringEntry(
          history: shown.history,
          onActivated: () => BodyCheckInSheet.show(context),
        )
      : null;

  Future<void> _askForChange() async {
    final DraftReviewNotifier review = ref.read(draftReviewProvider.notifier);
    final bool? isSent = await DraftChangeSheet.show(
      context,
      controller: _changeController,
      failureMessage: ref.read(draftReviewProvider).failure?.message,
    );
    if (!mounted) return;
    if (isSent != true) {
      review.dismissFailure();
      return;
    }
    final isChanged = await review.rewrite(_changeController.text);
    if (isChanged && mounted) _changeController.clear();
  }

  /// Puts the failed words back in the box and opens it, unless another tab or
  /// screen is in front; then the failure waits above Change.
  void _offerAnotherTry(DraftUpdateFailure? failure) {
    if (failure == null) return;
    _changeController.text = failure.words;
    if (!Visibility.of(context)) return;
    if (ModalRoute.of(context)?.isCurrent ?? true) _askForChange();
  }

  Future<void> _editExercise(TodayReady today, DraftPosition position) async {
    final draft = SessionDraft(today.template);
    final exercise = draft.at(position);
    if (exercise == null) return;
    final row = draft.rowOf(position);
    final DraftReviewNotifier review = ref.read(draftReviewProvider.notifier);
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
    final name = exercise.name;
    switch (edit) {
      case NumbersChosen(:final numbers):
        await review.setNumbers(position, name, numbers);
      case MoveAsked(:final up):
        await review.move(position, name, up: up);
      case RemovalAsked():
        await review.remove(position, name);
      case ChangeSaid(:final words):
        await review.rewriteExercise(position, words);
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
    final DraftReviewNotifier review = ref.read(draftReviewProvider.notifier);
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
    if (picked != null) await review.add(blockIndex, picked);
  }
}
