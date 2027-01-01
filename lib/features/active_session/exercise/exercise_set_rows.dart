import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/features/active_session/exercise/exercise_set_plan_context.dart';
import 'package:workouts/features/active_session/exercise/rest_between_sets.dart';
import 'package:workouts/features/active_session/exercise/set_log_input.dart';
import 'package:workouts/features/active_session/exercise/set_rail.dart';
import 'package:workouts/features/active_session/exercise_timer_panel.dart';
import 'package:workouts/features/active_session/session_detail/session_set_log_row.dart';
import 'package:workouts/models/session.dart';

/// An exercise's sets in order, joined by the rest between them, with the
/// controls for the next set directly under that set.
class const ExerciseSetRows({
  required final ExerciseSetPlanContext plan,
  required final ExerciseCountdown? countdown,
  required final bool isNextRecommended,

  /// What [nextSetControls] show for the next set, if they show its numbers.
  required final SetLogInput? nextSetInput,

  /// Null when no set is logged.
  required final VoidCallback? onLastSetUndone,

  /// Under the last set once every planned set is logged.
  required final Widget nextSetControls,
  final Widget? warmupControls,
}) extends StatelessWidget {
  static const _shortestGapWorthShowing = Duration(seconds: 10);
  static const _longestGapWorthShowing = Duration(hours: 1);

  @override
  Widget build(BuildContext context) {
    final logs = plan.exerciseLogs;
    final int slotCount = plan.plannedSetCount;
    final logsByIndex = {for (final log in logs) log.setIndex: log};
    final extras = logs.where((log) => log.setIndex >= slotCount).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(context, extras, logged: logs.length - extras.length),
        for (var index = 0; index < slotCount; index++) ...[
          if (index > 0 && index < logs.length)
            _betweenLoggedSets(logsByIndex[index - 1], logsByIndex[index]),
          if (index > 0 && index == logs.length)
            RestBetweenSets(
              plan: plan,
              countdown: countdown,
              isNextRecommended: isNextRecommended,
              nextSetReps: nextSetInput?.reps,
            ),
          SessionSetLogRow(
            exercise: plan.exercise,
            setIndex: index,
            log: logsByIndex[index],
            isNext: index == logs.length,
            nextSetInput: index == logs.length ? nextSetInput : null,
            onUndone: extras.isEmpty && index == logs.length - 1
                ? onLastSetUndone
                : null,
          ),
          if (index == logs.length) _indentedNextSetControls(),
        ],
        if (logs.length >= slotCount) _indentedNextSetControls(),
      ],
    );
  }

  Widget _indentedNextSetControls() => Padding(
    key: const ValueKey('next set controls'),
    padding: const EdgeInsets.only(
      left: SetRail.contentIndent,
      top: ELayout.spaceXs,
      bottom: ELayout.spaceSm,
    ),
    child: nextSetControls,
  );

  /// The time from finishing one set to finishing the next, so it includes
  /// doing the later set. Left out for sets logged together after the fact.
  Widget _betweenLoggedSets(SessionSetLog? earlier, SessionSetLog? later) {
    final DateTime? earlierDoneAt = earlier?.loggedAt;
    final DateTime? laterDoneAt = later?.loggedAt;
    if (earlierDoneAt == null || laterDoneAt == null) return const SetRail();
    final Duration gap = laterDoneAt.difference(earlierDoneAt);
    if (gap < _shortestGapWorthShowing || gap > _longestGapWorthShowing) {
      return const SetRail();
    }
    return SetRail(
      child: Text(
        '${gap.formattedMinutesSeconds} between sets',
        style: EText.caption.muted,
      ),
    );
  }

  Widget _heading(
    BuildContext context,
    List<SessionSetLog> extras, {
    required int logged,
  }) => ConstrainedBox(
    // As tall as the warmup controls, which leave once working sets start.
    constraints: const BoxConstraints(minHeight: 32),
    child: Row(
      children: [
        Expanded(
          child: Text(
            [
              '$logged of ${plan.plannedSetCount} sets',
              if (plan.restDuration > Duration.zero)
                'rest ${plan.restDuration.formattedMinutesSeconds}',
            ].join(' · '),
            style: EText.caption.copyWith(color: EColors.textSecondary),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        ?warmupControls,
        // Extra sets have no row, which keeps the card its size, so undoing
        // one is offered here.
        if (extras.isNotEmpty) ...[
          if (onLastSetUndone != null) _headingButton('Undo', onLastSetUndone!),
          _headingButton(
            '${extras.length} extra',
            () => _showExtraSets(context, extras),
          ),
        ],
      ],
    ),
  );

  Widget _headingButton(String label, VoidCallback onPressed) => TextButton(
    style: TextButton.styleFrom(
      minimumSize: const Size(0, 32),
      padding: const EdgeInsets.symmetric(horizontal: ELayout.spaceSm),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    ),
    onPressed: onPressed,
    child: Text(label),
  );

  void _showExtraSets(BuildContext context, List<SessionSetLog> extras) {
    showModalBottomSheet<void>(
      context: context,
      builder: (_) => ESheetPanel.compact(
        child: ESelectionArea(
          child: ListView(
            shrinkWrap: true,
            padding: ELayout.pagePadding,
            children: [
              Text('Extra sets', style: EText.sectionTitle),
              ELayout.vSpace.sm,
              for (final log in extras)
                SessionSetLogRow(
                  exercise: plan.exercise,
                  setIndex: log.setIndex,
                  log: log,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
