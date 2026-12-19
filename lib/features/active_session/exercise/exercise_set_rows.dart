import 'package:ethan_ui/ethan_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/features/active_session/exercise/exercise_set_plan_context.dart';
import 'package:workouts/features/active_session/session_detail/session_set_log_row.dart';
import 'package:workouts/models/session.dart';

class const ExerciseSetRows({required final ExerciseSetPlanContext plan})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final logs = plan.exerciseLogs;
    final int slotCount = plan.plannedSetCount;
    final logsByIndex = {for (final log in logs) log.setIndex: log};
    final extras = logs.where((log) => log.setIndex >= slotCount).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _heading(context, extras, logged: logs.length - extras.length),
        for (var index = 0; index < slotCount; index++)
          SessionSetLogRow(
            exercise: plan.exercise,
            setIndex: index,
            log: logsByIndex[index],
            isNext: index == logs.length,
          ),
      ],
    );
  }

  Widget _heading(
    BuildContext context,
    List<SessionSetLog> extras, {
    required int logged,
  }) => Row(
    children: [
      Expanded(
        child: Text(
          'Sets · $logged of ${plan.plannedSetCount} logged',
          style: EText.caption.copyWith(color: EColors.textSecondary),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      Visibility(
        visible: extras.isNotEmpty,
        maintainState: true,
        maintainAnimation: true,
        maintainSize: true,
        child: TextButton(
          onPressed: () => _showExtraSets(context, extras),
          child: Text('${extras.length} extra'),
        ),
      ),
    ],
  );

  void _showExtraSets(BuildContext context, List<SessionSetLog> extras) {
    showModalBottomSheet<void>(
      context: context,
      builder: (_) => SelectionArea(
        child: SafeArea(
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
