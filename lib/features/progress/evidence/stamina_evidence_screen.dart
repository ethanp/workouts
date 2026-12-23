import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/balance/stamina_answer.dart';
import 'package:workouts/balance/training_history.dart';
import 'package:workouts/balance/zone_two_week.dart';
import 'package:workouts/features/history/charts/weekly_bar_chart.dart';
import 'package:workouts/features/progress/answer_verdict_mark.dart';
import 'package:workouts/features/progress/evidence/evidence_screen.dart';
import 'package:workouts/features/progress/evidence/evidence_section.dart';
import 'package:workouts/features/progress/strength_value_scale.dart';
import 'package:workouts/theme/hr_zone_palette.dart';

/// Weekly Zone 2 minutes against the goal, and running ease when there are
/// runs.
class const StaminaEvidenceScreen() extends StatelessWidget {
  static const _runEaseHeight = 140.0;

  @override
  Widget build(BuildContext context) {
    return EvidenceScreen<StaminaAnswer>(
      answerOf: (history) => history.stamina,
      evidenceOf: (history, stamina) => [
        if (stamina.weeks.isNotEmpty) ...[
          _zoneTwoByWeek(history, stamina.weeks),
          if (stamina.workoutsMissingHeartRate > 0)
            _missingHeartRate(stamina.weeks),
        ],
        if (stamina.runEase.isNotEmpty) _runEase(history, stamina),
      ],
    );
  }

  String _weekLabel(DateTime weekStart) =>
      '${weekStart.month}/${weekStart.day}';

  Widget _zoneTwoByWeek(TrainingHistory history, List<ZoneTwoWeek> weeks) {
    final currentWeek = TrainingHistory.weekStartOf(history.now);
    return WeeklyBarChart(
      title: 'Zone 2 minutes',
      barColor: HrZonePalette.zone2,
      goalLine: ChartGoalLine(
        target: ZoneTwoWeek.goalMinutes.toDouble(),
        label: '${ZoneTwoWeek.goalMinutes} min goal',
        color: EColors.textPrimary,
      ),
      formatValue: (minutes) => '${minutes.round()}m',
      weeks: [
        for (final week in weeks)
          WeekData(
            label: _weekLabel(week.weekStart),
            weekStart: week.weekStart,
            value: week.minutes?.toDouble() ?? 0,
            isMissing: week.minutes == null,
            isCurrent: week.weekStart == currentWeek,
            includeInAverage:
                week.minutes != null && week.weekStart != currentWeek,
          ),
      ],
    );
  }

  Widget _missingHeartRate(List<ZoneTwoWeek> weeks) {
    return EvidenceSection(
      title: 'Missing heart rate',
      explanation: 'These minutes are unknown, not zero.',
      child: ELabelValueTable(
        rows: [
          for (final week in weeks)
            if (week.workoutsMissingHeartRate > 0)
              Text(
                'Week of ${_weekLabel(week.weekStart)}: '
                '${week.workoutsMissingHeartRate} of ${week.workoutCount} '
                '${week.workoutCount == 1 ? 'workout' : 'workouts'} '
                'without heart rate',
                style: EText.body.small,
              ),
        ],
      ),
    );
  }

  Widget _runEase(TrainingHistory history, StaminaAnswer stamina) {
    final runs = stamina.runEase;
    return EvidenceSection(
      title: 'Running ease',
      trailing: AnswerVerdictMark(stamina.runEaseVerdict),
      explanation:
          'Per heartbeat: distance covered each beat. Higher is easier.',
      child: SizedBox(
        height: _runEaseHeight,
        child: EChart<DateTime>(
          start: history.now.startOfDay.shiftedByDays(
            -2 * TrainingHistory.comparisonWindowDays,
          ),
          end: history.now,
          valueScale: scaleShowingStrengthChange(
            runs.map((run) => run.metersPerHeartbeat).toList(),
          ),
          series: [
            EChartSeries.lineAndDots(
              id: 'run ease',
              color: EColors.accentGlow,
              strokeWidth: 2,
              points: [
                for (final run in runs)
                  EChartPoint(
                    date: run.ranAt,
                    value: run.metersPerHeartbeat,
                    id: run.ranAt,
                    color: EColors.accentGlow,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
