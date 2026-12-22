import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_utils/ethan_utils.dart';

import 'package:material_ui/material_ui.dart';
import 'package:workouts/features/history/charts/rolling_daily_point.dart';

class const RollingDailyGoal({
  required final double value,
  required final String label,
  required final Color color,
});

class RollingDailyPainter({
  required final List<RollingDailyPoint> points,
  required final List<RollingDailyGoal> goals,
  required final Color lineColor,
  required final String Function(double value) formatValue,
  required final EChartValueScale Function(double peak) valueScaleCoveringPeak,
  final DateTime? displayStart,
  final DateTime? displayEnd,
  final RollingDailyPoint? inspectedPoint,
}) extends CustomPainter {
  static const leftPadding = 36.0;
  static const rightPadding = 12.0;

  @override
  void paint(Canvas canvas, Size size) {
    final visiblePoints = _visiblePoints();
    if (visiblePoints.length < 2) return;

    final plot = _plotAcrossVisibleDates(size, visiblePoints);
    _paintDateGridAndYearBoundaries(canvas, plot);
    _strokeTrailingWindowGoals(canvas, plot);
    _strokeSmoothedTrailingSevenDayTotal(canvas, plot, visiblePoints);
    _paintDayDotsWhenUnderNinetyPoints(canvas, plot, visiblePoints);
    _paintGoalLabelsOverSeries(canvas, plot);
    _paintInspectedDay(canvas, plot);
    _paintValueTicks(canvas, plot);
  }

  EChartPlot _plotAcrossVisibleDates(
    Size size,
    List<RollingDailyPoint> visiblePoints,
  ) {
    return EChartPlot(
      size: size,
      leftPadding: leftPadding,
      rightPadding: rightPadding,
      topPadding: 8,
      bottomPadding: 24,
      start: displayStart ?? visiblePoints.first.date,
      end: displayEnd ?? visiblePoints.last.date,
      valueScale: _valueScaleCoveringVisiblePeak(visiblePoints),
    );
  }

  EChartValueScale _valueScaleCoveringVisiblePeak(
    List<RollingDailyPoint> visiblePoints,
  ) {
    return valueScaleCoveringPeak(
      [
        ...visiblePoints.map((point) => point.smoothedValue),
        ...goals.map((goal) => goal.value),
      ].max,
    );
  }

  void _paintDateGridAndYearBoundaries(Canvas canvas, EChartPlot plot) {
    _strokeValueTickGuides(canvas, plot);
    final chrome = EChartChrome(plot);
    chrome.strokePlotEdges(canvas);
    chrome.paintYearBoundaryGuides(canvas);
    chrome.paintDateTicks(canvas);
  }

  void _strokeValueTickGuides(Canvas canvas, EChartPlot plot) {
    final gridPaint = Paint()
      ..color = EColors.border.withValues(alpha: 0.4)
      ..strokeWidth = 0.5;

    for (final tick in plot.valueScale.ticks) {
      if (tick <= plot.valueScale.min || tick >= plot.valueScale.max) continue;
      final lineY = plot.yForValue(tick);
      canvas.drawLine(
        Offset(plot.left, lineY),
        Offset(plot.right, lineY),
        gridPaint,
      );
    }
  }

  void _strokeTrailingWindowGoals(Canvas canvas, EChartPlot plot) {
    for (final goal in goals) {
      final goalY = plot.yForValue(goal.value);
      final goalPaint = Paint()
        ..color = goal.color.withValues(alpha: 0.35)
        ..strokeWidth = 1;
      canvas.drawLine(
        Offset(plot.left, goalY),
        Offset(plot.right, goalY),
        goalPaint,
      );
    }
  }

  /// After the series and backed, so a line running at a goal does not strike
  /// its name through.
  void _paintGoalLabelsOverSeries(Canvas canvas, EChartPlot plot) {
    for (final goal in goals) {
      _paintTrailingWindowGoalLabel(
        canvas,
        goal,
        Offset(plot.right - 8, plot.yForValue(goal.value) - 14),
      );
    }
  }

  void _paintTrailingWindowGoalLabel(
    Canvas canvas,
    RollingDailyGoal goal,
    Offset position,
  ) {
    final textPainter = TextPainter(
      text: TextSpan(
        text: goal.label,
        style: EText.body.tiny.copyWith(
          color: goal.color.withValues(alpha: 0.7),

          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final Offset topLeft = Offset(
      position.dx - textPainter.width,
      position.dy,
    );
    canvas.drawRect(
      topLeft & textPainter.size,
      Paint()..color = EColors.backgroundLift.withValues(alpha: 0.9),
    );
    textPainter.paint(canvas, topLeft);
  }

  /// Dashed and faded where unmeasured days pull the line below the truth, so
  /// a dip there does not read as a drop in training.
  void _strokeSmoothedTrailingSevenDayTotal(
    Canvas canvas,
    EChartPlot plot,
    List<RollingDailyPoint> visiblePoints,
  ) {
    final measured = Path();
    final incomplete = Path();
    Offset offsetOf(RollingDailyPoint point) => Offset(
      plot.xForDate(point.date),
      plot.yForValue(point.smoothedValue),
    );
    for (var index = 1; index < visiblePoints.length; index++) {
      final from = offsetOf(visiblePoints[index - 1]);
      final to = offsetOf(visiblePoints[index]);
      final path = visiblePoints[index].trendIsIncomplete
          ? incomplete
          : measured;
      path
        ..moveTo(from.dx, from.dy)
        ..lineTo(to.dx, to.dy);
    }

    final linePaint = Paint()
      ..color = lineColor
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(measured, linePaint);
    _strokeEveryOtherStretch(
      canvas,
      incomplete,
      linePaint
        ..color = lineColor.withValues(alpha: 0.45)
        ..strokeWidth = 1.5,
    );
  }

  /// Each day is its own short segment, so half of each makes an even dash.
  void _strokeEveryOtherStretch(Canvas canvas, Path path, Paint paint) {
    for (final segment in path.computeMetrics()) {
      canvas.drawPath(segment.extractPath(0, segment.length / 2), paint);
    }
  }

  void _paintDayDotsWhenUnderNinetyPoints(
    Canvas canvas,
    EChartPlot plot,
    List<RollingDailyPoint> visiblePoints,
  ) {
    if (visiblePoints.length > 90) return;

    final pointPaint = Paint()..color = lineColor;
    for (final point in visiblePoints) {
      if (point.trendIsIncomplete) continue;
      canvas.drawCircle(
        Offset(plot.xForDate(point.date), plot.yForValue(point.smoothedValue)),
        2,
        pointPaint,
      );
    }
  }

  void _paintInspectedDay(Canvas canvas, EChartPlot plot) {
    final inspected = inspectedPoint;
    if (inspected == null) return;

    final hoveredX = plot.xForDate(inspected.date);
    final hoveredY = plot.yForValue(inspected.smoothedValue);
    final markerPaint = Paint()
      ..color = EColors.textTertiary.withValues(alpha: 0.6)
      ..strokeWidth = 1;
    final ringPaint = Paint()
      ..color = lineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    canvas.drawLine(
      Offset(hoveredX, plot.top),
      Offset(hoveredX, plot.bottom),
      markerPaint,
    );
    canvas.drawCircle(Offset(hoveredX, hoveredY), 5, ringPaint);
  }

  void _paintValueTicks(Canvas canvas, EChartPlot plot) {
    for (final tick in plot.valueScale.ticks) {
      final textPainter = TextPainter(
        text: TextSpan(text: formatValue(tick), style: EChartAxis.tickLabel),
        textAlign: TextAlign.right,
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout(maxWidth: plot.left - 4);
      final tickY = (plot.yForValue(tick) - textPainter.height / 2).clamp(
        plot.top,
        plot.bottom - textPainter.height,
      );
      textPainter.paint(
        canvas,
        Offset(plot.left - textPainter.width - 4, tickY),
      );
    }
  }

  List<RollingDailyPoint> _visiblePoints() {
    return points.where((point) {
      if (displayStart != null && point.date.isBefore(displayStart!)) {
        return false;
      }
      if (displayEnd != null && point.date.isAfter(displayEnd!)) {
        return false;
      }
      return true;
    }).toList();
  }

  @override
  bool shouldRepaint(covariant RollingDailyPainter oldDelegate) =>
      points != oldDelegate.points ||
      goals != oldDelegate.goals ||
      lineColor != oldDelegate.lineColor ||
      displayStart != oldDelegate.displayStart ||
      displayEnd != oldDelegate.displayEnd ||
      inspectedPoint?.date != oldDelegate.inspectedPoint?.date ||
      inspectedPoint?.smoothedValue !=
          oldDelegate.inspectedPoint?.smoothedValue;
}
