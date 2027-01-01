import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/features/active_session/active_session_provider.dart';
import 'package:workouts/features/active_session/block_progress.dart';
import 'package:workouts/features/active_session/early_stopped_notifier.dart';
import 'package:workouts/features/library/exercise_picker_screen.dart';
import 'package:workouts/features/active_session/exercise/dismissible_exercise_card.dart';

class const BlockView({required final SessionBlock block})
    extends ConsumerStatefulWidget {
  @override
  ConsumerState<BlockView> createState() => _BlockViewState();
}

class _BlockViewState() extends ConsumerState<BlockView> {
  final _scrollController = ScrollController();
  final _exerciseKeys = <String, GlobalKey>{};

  /// Slow enough to follow the cards as they move.
  static const _scrollToNextDuration = Duration(milliseconds: 500);

  @override
  void initState() {
    super.initState();
    for (final exercise in widget.block.exercises) {
      _exerciseKeys[exercise.id] = GlobalKey();
    }
  }

  @override
  void didUpdateWidget(covariant BlockView oldWidget) {
    super.didUpdateWidget(oldWidget);
    for (final exercise in widget.block.exercises) {
      _exerciseKeys.putIfAbsent(exercise.id, () => GlobalKey());
    }
    if (_lastSetWasLoggedSince(oldWidget.block)) _scrollToNextUnfinished();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final String? roundLabel = widget.block.roundLabel;
    final nextExerciseId = _nextRecommendedExerciseId();

    return ReorderableListView.builder(
      scrollController: _scrollController,
      // Lays out every card, however far down: a card that is not laid out
      // has no position to scroll to. A block holds only a few exercises.
      scrollCacheExtent: const ScrollCacheExtent.pixels(100000),
      padding: const EdgeInsets.all(ELayout.spaceLg),
      buildDefaultDragHandles: false,
      header: _stickyHeader(context, roundLabel: roundLabel),
      itemCount: widget.block.exercises.length,
      itemBuilder: (context, index) =>
          _exerciseItem(index, nextExerciseId: nextExerciseId),
      onReorderItem: _persistExerciseOrder,
    );
  }

  Widget _stickyHeader(BuildContext context, {required String? roundLabel}) {
    return ESelectionArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _blockHeader(context),
          if (roundLabel != null) ...[
            ELayout.vSpace.xs,
            _roundBadge(roundLabel),
            ELayout.vSpace.md,
          ] else
            ELayout.vSpace.sm,
        ],
      ),
    );
  }

  Widget _exerciseItem(int index, {required String? nextExerciseId}) {
    final exercise = widget.block.exercises[index];
    return KeyedSubtree(
      key: ValueKey('reorder-${exercise.id}'),
      child: DismissibleExerciseCard(
        wrapperKey: _exerciseKeys[exercise.id],
        block: widget.block,
        exercise: exercise,
        isNextRecommended: exercise.id == nextExerciseId,
        dragHandle: ReorderableDragStartListener(
          index: index,
          child: const _ExerciseDragHandle(),
        ),
      ),
    );
  }

  void _persistExerciseOrder(int oldIndex, int newIndex) {
    final reordered = [...widget.block.exercises];
    final moved = reordered.removeAt(oldIndex);
    reordered.insert(newIndex, moved);
    ref
        .read(activeSessionProvider.notifier)
        .reorderExercises(
          widget.block,
          reordered.map((exercise) => exercise.id).toList(),
        );
  }

  /// Pick the first exercise in this block with unfinished sets that the
  /// user hasn't flagged early-stopped, so the timer auto-flow respects
  /// "I'm done with this one".
  String? _nextRecommendedExerciseId() {
    return ref
        .watch(blockProgressProvider(widget.block))
        .firstUnfinishedExercise()
        ?.id;
  }

  Widget _blockHeader(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            widget.block.type.nameAsCapitalizedWords,
            style: EText.sectionTitle,
          ),
        ),
        InkWell(
          onTap: () => _showExercisePicker(context),
          child: Container(
            padding: const EdgeInsets.all(ELayout.spaceSm),
            decoration: BoxDecoration(
              color: EColors.accent.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(ELayout.radiusSm),
              border: Border.all(color: EColors.accent.withValues(alpha: 0.3)),
            ),
            child: const Icon(Icons.add, color: EColors.accent, size: 20),
          ),
        ),
      ],
    );
  }

  Widget _roundBadge(String label) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: ELayout.spaceMd,
          vertical: ELayout.spaceXs,
        ),
        decoration: BoxDecoration(
          color: EColors.surface,
          borderRadius: BorderRadius.circular(ELayout.radiusMd),
          border: Border.all(color: EColors.borderStrong),
        ),
        child: Text(
          label,
          style: EText.caption.copyWith(
            color: EColors.textTertiary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  /// Reads the logs rather than the log button, so a set finished by the
  /// timer or logged on the watch counts too.
  bool _lastSetWasLoggedSince(SessionBlock previousBlock) {
    if (previousBlock.id != widget.block.id) return false;
    final EarlyStopped earlyStopped = ref.read(earlyStoppedProvider);
    final previousProgress = BlockProgress(previousBlock, earlyStopped);
    final previouslyUnfinished = {
      for (final progress in previousProgress.exerciseProgress)
        if (!progress.isComplete) progress.exercise.id: progress.loggedCount,
    };
    return BlockProgress(widget.block, earlyStopped).exerciseProgress.any((
      progress,
    ) {
      final int? previousCount = previouslyUnfinished[progress.exercise.id];
      return previousCount != null &&
          progress.isComplete &&
          progress.loggedCount > previousCount;
    });
  }

  /// Goes to the exercise marked as next. Does nothing once the block is
  /// finished: the session screen then slides to the next block.
  void _scrollToNextUnfinished() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final String? nextExerciseId = ref
          .read(blockProgressProvider(widget.block))
          .firstUnfinishedExercise()
          ?.id;
      final RenderObject? nextCard = _exerciseKeys[nextExerciseId]
          ?.currentContext
          ?.findRenderObject();
      if (nextCard == null) return;
      // Scrollable.ensureVisible would also nudge the block pager sideways.
      _scrollController.position.ensureVisible(
        nextCard,
        duration: _scrollToNextDuration,
        curve: Curves.easeInOutCubic,
        alignment: 0.05,
      );
    });
  }

  Future<void> _showExercisePicker(BuildContext context) async {
    final exercise = await Navigator.of(context).push<WorkoutExercise>(
      MaterialPageRoute(
        builder: (_) =>
            ExercisePickerScreen(excludeIds: widget.block.exerciseIds),
      ),
    );
    if (mounted && exercise != null) {
      ref
          .read(activeSessionProvider.notifier)
          .addExercise(widget.block, exercise);
    }
  }
}

class const _ExerciseDragHandle() extends StatelessWidget {
  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(horizontal: ELayout.spaceSm),
    child: Icon(Icons.drag_handle, size: 20, color: EColors.textTertiary),
  );
}
