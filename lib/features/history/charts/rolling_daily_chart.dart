import 'package:ethan_utils/ethan_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ethan_ui/ethan_ui.dart';
import 'package:workouts/features/history/charts/rolling_daily_painter.dart';
import 'package:workouts/features/history/charts/rolling_daily_point.dart';

/// A smoothed trailing-7-day line chart with goal reference lines. The
/// inspected day starts as the latest visible day; tap or hover the plot to
/// move it.
class const RollingDailyChart({
  required final String title,
  required final List<RollingDailyPoint> points,
  required final List<RollingDailyGoal> goals,
  required final Color lineColor,
  required final String Function(double value) formatValue,
  required final EChartValueScale Function(double peak) valueScaleCoveringPeak,
  final String emptySummaryLabel = 'No data yet',

  /// What the chart counts, where the title cannot say.
  final String? explanation,
  final DateTime? displayStart,
  final DateTime? displayEnd,
  final Widget? rangeScrubber,
}) extends StatefulWidget {
  @override
  State<RollingDailyChart> createState() => _RollingDailyChartState();
}

class _RollingDailyChartState() extends State<RollingDailyChart> {
  DateTime? _inspectedDate;

  @override
  Widget build(BuildContext context) => _chartCard();

  Widget _chartCard() {
    return Container(
      padding: const EdgeInsets.all(ELayout.spaceMd),
      decoration: BoxDecoration(
        color: EColors.backgroundLift,
        borderRadius: BorderRadius.circular(ELayout.radiusMd),
        border: Border.all(color: EColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _header(),
          ..._explanation(),
          ..._inspectedDaySummary(),
          ELayout.vSpace.md,
          _chartArea(),
          ..._rangeScrubber(),
        ],
      ),
    );
  }

  Widget _header() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(widget.title, style: EText.sectionTitle),
        if (_visiblePoints().isEmpty)
          Text(
            widget.emptySummaryLabel,
            style: EText.caption.copyWith(color: EColors.textMuted),
          ),
      ],
    );
  }

  List<Widget> _explanation() {
    final lines = [
      ?widget.explanation,
      if (_visiblePoints().any((point) => point.trendIsIncomplete))
        'Dashed: a workout there had no heart rate, so the truth is higher.',
    ];
    return [
      for (final line in lines)
        Text(line, style: EText.caption.copyWith(color: EColors.textMuted)),
    ];
  }

  Widget _chartArea() {
    if (widget.points.length < 2) return _emptyState();

    return SizedBox(
      height: 180,
      child: LayoutBuilder(
        builder: (context, constraints) => _plot(constraints),
      ),
    );
  }

  Widget _plot(BoxConstraints constraints) {
    final plot = CustomPaint(
      size: Size(constraints.maxWidth, constraints.maxHeight),
      painter: RollingDailyPainter(
        points: widget.points,
        goals: widget.goals,
        lineColor: widget.lineColor,
        formatValue: widget.formatValue,
        valueScaleCoveringPeak: widget.valueScaleCoveringPeak,
        displayStart: widget.displayStart,
        displayEnd: widget.displayEnd,
        inspectedPoint: _visibleInspectedPoint(),
      ),
    );
    return MouseRegion(
      onHover: (event) => _inspectAt(event.localPosition, constraints),
      child: GestureDetector(
        onTapDown: (details) => _inspectAt(details.localPosition, constraints),
        child: plot,
      ),
    );
  }

  List<Widget> _inspectedDaySummary() {
    final RollingDailyPoint? inspectedPoint = _visibleInspectedPoint();
    if (inspectedPoint == null) return const [];
    return [
      ELayout.vSpace.xs,
      Text(
        '${inspectedPoint.date.monthDayCaption} · '
        'last 7 days ${_sevenDayTotal(inspectedPoint)} · '
        'smoothed ${widget.formatValue(inspectedPoint.smoothedValue)}',
        style: EText.caption.inChartFont.copyWith(color: EColors.textTertiary),
      ),
    ];
  }

  String _sevenDayTotal(RollingDailyPoint point) {
    final total = widget.formatValue(point.rollingValue);
    if (!point.totalIsIncomplete) return total;
    return point.rollingValue == 0 ? 'unknown' : 'at least $total';
  }

  void _inspectAt(Offset position, BoxConstraints constraints) {
    final RollingDailyPoint? nearestPoint = _nearestPoint(
      position,
      constraints,
    );
    if (nearestPoint == null) return;
    setState(() => _inspectedDate = nearestPoint.date);
  }

  List<Widget> _rangeScrubber() {
    if (widget.rangeScrubber == null) return const [];
    return [ELayout.vSpace.sm, widget.rangeScrubber!];
  }

  Widget _emptyState() {
    return SizedBox(
      height: 180,
      child: Center(child: Text('Need 2+ days of data', style: EText.caption)),
    );
  }

  RollingDailyPoint? _visibleInspectedPoint() {
    final List<RollingDailyPoint> visiblePoints = _visiblePoints();
    if (visiblePoints.isEmpty) return null;
    final DateTime? inspectedDate = _inspectedDate;
    if (inspectedDate == null) return visiblePoints.last;
    return visiblePoints.reduce((nearestPoint, point) {
      final int pointDistance = point.date
          .difference(inspectedDate)
          .inSeconds
          .abs();
      final int nearestDistance = nearestPoint.date
          .difference(inspectedDate)
          .inSeconds
          .abs();
      return pointDistance < nearestDistance ? point : nearestPoint;
    });
  }

  List<RollingDailyPoint> _visiblePoints() {
    final displayStart = widget.displayStart;
    final displayEnd = widget.displayEnd;
    return widget.points.where((point) {
      if (displayStart != null && point.date.isBefore(displayStart)) {
        return false;
      }
      if (displayEnd != null && point.date.isAfter(displayEnd)) {
        return false;
      }
      return true;
    }).toList();
  }

  RollingDailyPoint? _nearestPoint(
    Offset position,
    BoxConstraints constraints,
  ) {
    final visiblePoints = _visiblePoints();
    if (visiblePoints.isEmpty) return null;

    final minDate = widget.displayStart ?? visiblePoints.first.date;
    final maxDate = widget.displayEnd ?? visiblePoints.last.date;
    final chartWidth =
        constraints.maxWidth -
        RollingDailyPainter.leftPadding -
        RollingDailyPainter.rightPadding;
    if (chartWidth <= 0) return visiblePoints.last;

    final chartX = (position.dx - RollingDailyPainter.leftPadding).clamp(
      0.0,
      chartWidth,
    );
    final dateRangeSeconds = maxDate.difference(minDate).inSeconds.toDouble();
    if (dateRangeSeconds <= 0) return visiblePoints.last;

    final hoveredDate = minDate.add(
      Duration(seconds: (dateRangeSeconds * chartX / chartWidth).round()),
    );
    return visiblePoints.reduce(
      (nearestPoint, point) =>
          _distanceFromDate(point, hoveredDate) <
              _distanceFromDate(nearestPoint, hoveredDate)
          ? point
          : nearestPoint,
    );
  }

  int _distanceFromDate(RollingDailyPoint point, DateTime date) =>
      point.date.difference(date).inSeconds.abs();
}
