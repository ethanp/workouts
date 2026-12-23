import 'package:collection/collection.dart';
import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/balance/strength_answer.dart';
import 'package:workouts/balance/training_history.dart';
import 'package:workouts/features/progress/strength_value_scale.dart';
import 'package:workouts/models/weight.dart';

/// The weight of each session's best set over 8 weeks. The line above names
/// the set, reps included: the latest, or the one tapped or hovered.
class const BestSetChart({
  required final StrengthMove move,
  required final DateTime now,
}) extends StatefulWidget {
  static const _height = 140.0;

  @override
  State<BestSetChart> createState() => _BestSetChartState();
}

class _BestSetChartState() extends State<BestSetChart> {
  DateTime? _inspected;

  @override
  Widget build(BuildContext context) {
    final shown =
        widget.move.points.firstWhereOrNull(
          (point) => point.performedAt == _inspected,
        ) ??
        widget.move.points.last;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${shown.performedAt.monthDayCaption} · '
          '${shown.bestSet.label(widget.move.unit)}',
          style: EText.caption.inChartFont,
        ),
        SizedBox(height: BestSetChart._height, child: _chart()),
      ],
    );
  }

  double _weightInMoveUnit(StrengthPoint point) => switch (widget.move.unit) {
    WeightUnit.kilograms => point.bestSet.weight!.kilograms,
    WeightUnit.pounds => point.bestSet.weight!.pounds,
  };

  Widget _chart() {
    return EChart<DateTime>(
      start: widget.now.startOfDay.shiftedByDays(
        -2 * TrainingHistory.comparisonWindowDays,
      ),
      end: widget.now,
      valueScale: scaleShowingStrengthChange(
        widget.move.points.map(_weightInMoveUnit).toList(),
      ),
      onPointSelected: _inspect,
      onHoveredPoint: _inspect,
      series: [
        EChartSeries.lineAndDots(
          id: widget.move.name,
          color: EColors.accentGlow,
          strokeWidth: 2,
          points: [
            for (final point in widget.move.points)
              EChartPoint(
                date: point.performedAt,
                value: _weightInMoveUnit(point),
                id: point.performedAt,
                color: EColors.accentGlow,
              ),
          ],
        ),
      ],
    );
  }

  void _inspect(EChartSelectedPoint<DateTime>? selected) {
    if (selected == null) return;
    setState(() => _inspected = selected.pointId);
  }
}
