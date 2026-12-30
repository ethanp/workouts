import 'package:material_ui/material_ui.dart';
import 'package:ethan_ui/ethan_ui.dart';
import 'package:workouts/features/active_session/exercise/active_timer_store.dart';
import 'package:workouts/features/active_session/exercise/current_set_editor.dart';
import 'package:workouts/features/active_session/exercise/log_set_button.dart';
import 'package:workouts/features/active_session/exercise/exercise_card_menu_button.dart';
import 'package:workouts/features/active_session/exercise/exercise_interval_timer.dart';
import 'package:workouts/features/active_session/exercise/exercise_set_plan_context.dart';
import 'package:workouts/features/active_session/exercise/exercise_set_rows.dart';
import 'package:workouts/features/active_session/exercise/set_log_input.dart';
import 'package:workouts/features/active_session/exercise/warmup_set_stepper.dart';
import 'package:workouts/features/active_session/exercise_timer_panel.dart';
import 'package:workouts/models/workout_exercise.dart';
import 'package:workouts/widgets/expandable_cues.dart';

class const ExerciseCardContent({
  /// Stable identity for the embedded interval timer's persisted record.
  required final TimerIdentity timerIdentity,
  required final ExerciseSetPlanContext planContext,
  required final bool isNextRecommended,
  required final SetLogInput currentSetInput,
  required final ValueChanged<SetLogInput> onCurrentSetChanged,
  required final VoidCallback onLogSet,
  required final VoidCallback? onUnlogSet,
  required final Future<void> Function() onTimerCompleted,
  final VoidCallback? onExerciseHistoryRequested,
  final VoidCallback? onAiCoachRequested,
  final VoidCallback? onExerciseSwapRequested,
  final VoidCallback? onEquipmentWeightsRequested,
  final VoidCallback? onAddWarmupSet,
  final VoidCallback? onRemoveWarmupSet,
  final bool isStoppedEarly = false,
  final VoidCallback? onToggleStoppedEarly,

  /// Opaque widget rendered in the header's icon cluster. The host (e.g.
  /// `BlockView`) supplies a `ReorderableDragStartListener` here when the
  /// card lives inside a `ReorderableListView`; otherwise null hides the
  /// affordance. This card knows nothing about reorder semantics.
  final Widget? dragHandle,
}) extends StatelessWidget {
  WorkoutExercise get exercise => planContext.exercise;

  @override
  Widget build(BuildContext context) => ESelectableLines(
    child: Container(
      margin: const EdgeInsets.only(bottom: ELayout.spaceMd),
      padding: const EdgeInsets.all(ELayout.spaceMd),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _exerciseHeader(),
          ..._exerciseDetails(),
          ELayout.vSpace.sm,
          _sets(),
        ],
      ),
    ),
  );

  BoxDecoration _cardDecoration() {
    if (planContext.isFullyLogged) {
      return BoxDecoration(
        color: EColors.success.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(ELayout.radiusMd),
        border: Border.all(color: EColors.success.withValues(alpha: 0.4)),
      );
    }
    if (isStoppedEarly) {
      return BoxDecoration(
        color: EColors.warning.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(ELayout.radiusMd),
        border: Border.all(color: EColors.warning.withValues(alpha: 0.4)),
      );
    }
    return BoxDecoration(
      color: EColors.backgroundLift,
      borderRadius: BorderRadius.circular(ELayout.radiusMd),
      border: Border.all(color: EColors.border),
    );
  }

  List<Widget> _exerciseDetails() => [
    if (exercise.cues.isNotEmpty) ...[
      ELayout.vSpace.sm,
      ExpandableCues(cues: exercise.cues),
    ],
    if (planContext.showsTimingWarning) ...[
      ELayout.vSpace.xs,
      _timingWarning(),
    ],
  ];

  Widget _sets() {
    if (!planContext.hasTiming) return _setRows(null);
    return ExerciseIntervalTimer(
      identity: timerIdentity,
      planContext: planContext,
      isNextRecommended: isNextRecommended,
      onCompleted: onTimerCompleted,
      builder: _setRows,
    );
  }

  Widget _setRows(ExerciseCountdown? countdown) => ExerciseSetRows(
    plan: planContext,
    countdown: countdown,
    isNextRecommended: isNextRecommended,
    nextSetInput: planContext.showsCurrentSetEditor ? currentSetInput : null,
    onLastSetUndone: onUnlogSet,
    nextSetControls: _nextSetControls(countdown),
    warmupControls: _warmupControls(),
  );

  Widget _nextSetControls(ExerciseCountdown? countdown) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (countdown != null && planContext.hasTimedWork) ...[
        ExerciseTimerPanel(
          countdown: countdown,
          plannedWork: planContext.workDuration,
        ),
        ELayout.vSpace.md,
      ],
      if (planContext.showsCurrentSetEditor) ...[
        _currentSetEditor(),
        ELayout.vSpace.sm,
      ],
      LogSetButton(
        plan: planContext,
        input: currentSetInput,
        isProminent: isNextRecommended && !(countdown?.isResting ?? false),
        onLogSet: onLogSet,
      ),
    ],
  );

  /// Locked on a second side, which repeats the first. It stays in place,
  /// dimmed, so the card keeps its size.
  Widget _currentSetEditor() {
    final bool repeatsFirstSide = planContext.firstSideToRepeat != null;
    return IgnorePointer(
      ignoring: repeatsFirstSide,
      child: ExcludeFocus(
        excluding: repeatsFirstSide,
        child: Opacity(
          opacity: repeatsFirstSide ? 0.4 : 1,
          child: CurrentSetEditor(
            key: ValueKey(planContext.setDraftKey),
            exercise: exercise,
            input: currentSetInput,
            onChanged: onCurrentSetChanged,
          ),
        ),
      ),
    );
  }

  Widget? _warmupControls() {
    final warmupSets = planContext.warmupSets;
    final VoidCallback? onAdded = warmupSets.canAdd ? onAddWarmupSet : null;
    final VoidCallback? onRemoved = warmupSets.canRemove
        ? onRemoveWarmupSet
        : null;
    if (onAdded == null && onRemoved == null) return null;
    return WarmupSetStepper(onAdded: onAdded, onRemoved: onRemoved);
  }

  /// The plan sits under the name, so however long it runs it never narrows it.
  Widget _exerciseHeader() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _nameAndActions(),
      if (exercise.prescriptionLabel.isNotEmpty)
        Text(exercise.prescriptionLabel, style: EText.caption),
    ],
  );

  Widget _nameAndActions() => Row(
    children: [
      Expanded(child: Text(exercise.name, style: EText.cardTitle)),
      ExerciseCardMenuButton(
        exercise: exercise,
        onExerciseHistoryRequested: onExerciseHistoryRequested,
        onAiCoachRequested: onAiCoachRequested,
        onExerciseSwapRequested: onExerciseSwapRequested,
        onEquipmentWeightsRequested: exercise.supportsAddedWeight
            ? onEquipmentWeightsRequested
            : null,
        onToggleStoppedEarly: _canToggleStoppedEarly
            ? onToggleStoppedEarly
            : null,
        isStoppedEarly: isStoppedEarly,
      ),
      ?dragHandle,
    ],
  );

  /// The flag is only meaningful while the exercise isn't already fully
  /// logged — a green-decorated complete card has no use for an "early
  /// stopped" toggle. The host also opts in by wiring up the callback.
  bool get _canToggleStoppedEarly =>
      onToggleStoppedEarly != null && !planContext.isFullyLogged;

  Widget _timingWarning() => Container(
    padding: const EdgeInsets.symmetric(
      horizontal: ELayout.spaceSm,
      vertical: ELayout.spaceXs,
    ),
    decoration: BoxDecoration(
      color: EColors.warning.withValues(alpha: 0.15),
      borderRadius: BorderRadius.circular(ELayout.radiusSm),
      border: Border.all(color: EColors.warning.withValues(alpha: 0.3)),
    ),
    child: Text(
      'Timer unavailable (old session). Start a new session for auto-timer.',
      style: EText.caption.copyWith(color: EColors.warning),
    ),
  );
}
