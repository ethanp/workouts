import 'package:clock/clock.dart';
import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/balance/cardio_points_week.dart';
import 'package:workouts/models/cardio_session_verdict.dart';
import 'package:workouts/models/cardio_workout.dart';
import 'package:workouts/theme/cardio_points_palette.dart';

import 'cardio_detail_card.dart';

/// One line: how hard the workout was, when it was, and its minutes and cardio
/// points.
class const CardioSummaryCard({required final CardioWorkout workout})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) => CardioDetailCard(
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          CardioSessionVerdict.fromWorkout(workout).aerobicJob.label,
          style: EText.sectionTitle,
        ),
        _divider(),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(_startedAt, style: EText.caption),
          ),
        ),
        _divider(),
        _minutesAndPoints(),
      ],
    ),
  );

  Widget _divider() => Container(
    width: 1,
    height: 16,
    margin: const EdgeInsets.symmetric(horizontal: ELayout.spaceSm),
    color: EColors.border,
  );

  /// "Today 8:05 AM", "Yesterday 8:05 AM", or "Jun 17 8:05 AM".
  String get _startedAt {
    final startedAt = workout.startedAt.toLocal();
    final day = switch (startedAt.calendarDayDiff(clock.now())) {
      0 => 'Today',
      1 => 'Yesterday',
      _ => startedAt.monthDayCaption,
    };
    return '$day ${startedAt.clockTime()}';
  }

  Widget _minutesAndPoints() => Text.rich(
    TextSpan(
      text: '${workout.duration.inMinutes}m',
      children: [
        if (workout.hasRecordedHeartRate) ...[
          const TextSpan(text: ' · '),
          TextSpan(
            text: '${workout.zoneTime.cardioPoints}p',
            style: const TextStyle(
              color: CardioPointsPalette.count,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ],
    ),
    style: EText.caption,
  );
}
