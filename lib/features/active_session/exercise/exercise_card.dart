import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:workouts/features/active_session/active_session_provider.dart';
import 'package:workouts/features/active_session/early_stopped_notifier.dart';
import 'package:workouts/features/active_session/exercise/active_timer_store.dart';
import 'package:workouts/features/active_session/exercise/current_set_draft_controller.dart';
import 'package:workouts/features/active_session/exercise/equipment_weights_sheet.dart';
import 'package:workouts/features/active_session/exercise/exercise_card_content.dart';
import 'package:workouts/features/active_session/exercise/exercise_set_plan_context.dart';
import 'package:workouts/features/active_session/exercise/set_log_input.dart';
import 'package:workouts/features/active_session/exercise_chat/exercise_chat_screen.dart';
import 'package:workouts/features/active_session/exercise_history/exercise_history_screen.dart';
import 'package:workouts/features/active_session/replace_exercise/replace_exercise_picker_screen.dart';
import 'package:workouts/models/equipment_weights.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/session_rounds.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/providers/exercise_cues_provider.dart';
import 'package:workouts/widgets/replace_confirmation_dialog.dart';

class const ExerciseCard({
  required final SessionBlock block,
  required final WorkoutExercise exercise,
  required final bool isNextRecommended,
  final Widget? dragHandle,
}) extends ConsumerStatefulWidget {
  @override
  ConsumerState<ExerciseCard> createState() => _ExerciseCardState();
}

class _ExerciseCardState() extends ConsumerState<ExerciseCard> {
  final _currentSetDraftController = CurrentSetDraftController();

  ExerciseSetPlanContext get _planContext =>
      ExerciseSetPlanContext(block: widget.block, exercise: widget.exercise);

  @override
  void initState() {
    super.initState();
    _syncCurrentSetDraft();
  }

  @override
  void didUpdateWidget(covariant ExerciseCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncCurrentSetDraft();
  }

  @override
  Widget build(BuildContext context) {
    final WorkoutExercise exercise = widget.exercise;
    final List<String>? cues = ref
        .watch(exerciseCuesProvider(exercise.id))
        .value;
    final planContext = ExerciseSetPlanContext(
      block: widget.block,
      exercise: cues == null ? exercise : exercise.copyWith(cues: cues),
    );
    final isStoppedEarly = ref
        .watch(earlyStoppedProvider)
        .includes(blockId: widget.block.id, exerciseId: widget.exercise.id);
    return ExerciseCardContent(
      timerIdentity: _timerIdentity(),
      planContext: planContext,
      isNextRecommended: widget.isNextRecommended,
      currentSetInput: _currentSetDraftController.currentInput(planContext),
      onCurrentSetChanged: (input) =>
          setState(() => _currentSetDraftController.update(input)),
      onLogSet: _logSet,
      onUnlogSet: planContext.loggedSetCount == 0 ? null : _unlogSet,
      onTimerCompleted: _logSet,
      onExerciseSwapRequested: _runReplaceFlow,
      onEquipmentWeightsRequested: _chooseEquipmentWeights,
      onExerciseHistoryRequested: _openHistory,
      onAiCoachRequested: _openAskAi,
      onAddWarmupSet: () => ref
          .read(activeSessionProvider.notifier)
          .addWarmupSet(widget.block, widget.exercise),
      onRemoveWarmupSet: () => ref
          .read(activeSessionProvider.notifier)
          .removeWarmupSet(widget.block, widget.exercise),
      isStoppedEarly: isStoppedEarly,
      onToggleStoppedEarly: _toggleStoppedEarly,
      dragHandle: widget.dragHandle,
    );
  }

  /// The card only renders inside an active session, so the session id is
  /// always available — empty-string fallback exists purely to keep the
  /// type non-nullable down through `ExerciseIntervalTimer`; a missing
  /// session would also fail every other code path on this card.
  TimerIdentity _timerIdentity() {
    final String sessionId = ref.read(activeSessionProvider).value?.id ?? '';
    return TimerIdentity(
      sessionId: sessionId,
      blockId: widget.block.id,
      exerciseId: widget.exercise.id,
    );
  }

  void _toggleStoppedEarly() {
    ref
        .read(earlyStoppedProvider.notifier)
        .toggle(blockId: widget.block.id, exerciseId: widget.exercise.id);
  }

  Future<void> _chooseEquipmentWeights() async {
    final ActiveSessionNotifier activeSessionNotifier = ref.read(
      activeSessionProvider.notifier,
    );
    final EquipmentWeights? chosen = await EquipmentWeightsSheet.show(
      context,
      widget.exercise,
    );
    if (chosen == null) return;
    await activeSessionNotifier.setEquipmentWeights(widget.exercise, chosen);
  }

  void _openHistory() {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ExerciseHistoryScreen(exercise: widget.exercise),
      ),
    );
  }

  void _openAskAi() {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ExerciseChatScreen(exercise: widget.exercise),
      ),
    );
  }

  ExerciseSetPlanContext _syncedPlanContext() {
    final ExerciseSetPlanContext planContext = _planContext;
    _currentSetDraftController.syncToContext(planContext);
    return planContext;
  }

  Future<void> _logSet() async {
    final ActiveSessionNotifier activeSessionNotifier = ref.read(
      activeSessionProvider.notifier,
    );
    final ExerciseSetPlanContext planContext = _syncedPlanContext();
    final SetLogInput setLogInput = _currentSetDraftController.inputForLogging(
      planContext,
    );
    await activeSessionNotifier.logSet(
      block: widget.block,
      exercise: widget.exercise,
      weight: setLogInput.weight,
      reps: setLogInput.reps,
      duration: setLogInput.duration,
      unitRemaining: setLogInput.unitRemaining,
    );
  }

  void _syncCurrentSetDraft() {
    _currentSetDraftController.syncToContext(_planContext);
  }

  Future<void> _unlogSet() async {
    final ActiveSessionNotifier activeSessionNotifier = ref.read(
      activeSessionProvider.notifier,
    );
    await activeSessionNotifier.unlogSet(
      block: widget.block,
      exercise: widget.exercise,
    );
  }

  Future<void> _runReplaceFlow() async {
    final NavigatorState navigator = Navigator.of(context);
    final ActiveSessionNotifier activeSessionNotifier = ref.read(
      activeSessionProvider.notifier,
    );
    final excludeIds = widget.block.exercises
        .map((blockExercise) => blockExercise.id)
        .toSet();

    final WorkoutExercise? replacement = await navigator.push<WorkoutExercise>(
      MaterialPageRoute(
        builder: (_) => ReplaceExercisePickerScreen(
          originalExercise: widget.exercise,
          excludeIds: excludeIds,
        ),
      ),
    );
    if (replacement == null || !mounted) return;

    final Session? activeSession = ref.read(activeSessionProvider).value;
    if (activeSession == null) return;

    final int discardedLogCount = activeSession.loggedSetCountAcrossRoundsOf(
      blockId: widget.block.id,
      exerciseId: widget.exercise.id,
    );
    if (discardedLogCount > 0) {
      final int affectedBlockCount = activeSession
          .allRoundsOfBlock(widget.block.id)
          .length;
      final bool confirmed = await confirmReplaceWithLogs(
        context,
        loggedSetCount: discardedLogCount,
        affectedBlockCount: affectedBlockCount,
      );
      if (!confirmed || !mounted) return;
    }

    await activeSessionNotifier.replaceExercise(
      widget.block,
      widget.exercise.id,
      replacement,
    );
  }
}
