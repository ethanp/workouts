import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:ethan_ui/ethan_ui.dart';
import 'package:material_ui/material_ui.dart';

/// A value at [across], 0 the left edge and 1 the right.
class const SparklinePoint({
  required final double across,
  required final double value,
});

/// The shape of a trend, without axes. The charts with their numbers are on
/// the evidence screens.
class const AnswerSparkline._(final CustomPainter _painter)
    extends StatelessWidget {
  static const height = 34.0;

  /// One bar a week, up from zero. A null week has no measure and is drawn as
  /// "?", while a zero week is a flat mark. [fullHeight] fixes what the top
  /// stands for; without it, or past it, the largest week or the goal does.
  factory bars(List<double?> weeks, {double? goal, double? fullHeight}) =>
      AnswerSparkline._(_WeekBarsPainter(weeks, goal, fullHeight));

  factory line(
    List<SparklinePoint> points, {
    required double bottom,
    required double top,
  }) => AnswerSparkline._(_LinePainter(points, bottom, top));

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    width: double.infinity,
    child: CustomPaint(painter: _painter),
  );
}

class _WeekBarsPainter(
  final List<double?> _weeks,
  final double? _goal,
  final double? _fullHeight,
) extends CustomPainter {
  static const _gap = 3.0;

  @override
  void paint(Canvas canvas, Size size) {
    final peak = math.max(
      _weeks.nonNulls.fold(0.0, math.max),
      math.max(_goal ?? _fullHeight ?? 0, 0.01),
    );
    final barWidth = (size.width - _gap * (_weeks.length - 1)) / _weeks.length;
    for (final (week, value) in _weeks.indexed) {
      final left = week * (barWidth + _gap);
      if (value == null) {
        _markMissingWeek(canvas, Offset(left + barWidth / 2, size.height));
        continue;
      }
      final barHeight = math.max(2.0, value / peak * size.height);
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(left, size.height - barHeight, barWidth, barHeight),
          topLeft: const Radius.circular(3),
          topRight: const Radius.circular(3),
        ),
        Paint()..color = EColors.accentGlow.withValues(alpha: 0.75),
      );
    }
    final goal = _goal;
    if (goal != null) _dashGoal(canvas, size, size.height * (1 - goal / peak));
  }

  void _markMissingWeek(Canvas canvas, Offset bottomCenter) {
    final mark = TextPainter(
      text: TextSpan(
        text: '?',
        style: EText.caption.inChartFont.copyWith(color: EColors.textTertiary),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    mark.paint(canvas, bottomCenter - Offset(mark.width / 2, mark.height));
  }

  void _dashGoal(Canvas canvas, Size size, double goalY) {
    final dash = Paint()
      ..color = EColors.textTertiary
      ..strokeWidth = 1;
    final y = goalY.clamp(0.5, size.height);
    for (var x = 0.0; x < size.width; x += 8) {
      canvas.drawLine(
        Offset(x, y),
        Offset(math.min(x + 4, size.width), y),
        dash,
      );
    }
  }

  @override
  bool shouldRepaint(_WeekBarsPainter old) =>
      !const ListEquality<double?>().equals(_weeks, old._weeks) ||
      _goal != old._goal ||
      _fullHeight != old._fullHeight;
}

class _LinePainter(
  final List<SparklinePoint> _points,
  final double _bottom,
  final double _top,
) extends CustomPainter {
  static const _dotRadius = 3.0;

  @override
  void paint(Canvas canvas, Size size) {
    final span = _top - _bottom;
    final offsets = [
      for (final point in _points)
        Offset(
          _dotRadius + point.across * (size.width - 2 * _dotRadius),
          size.height -
              _dotRadius -
              (span == 0 ? 0.5 : (point.value - _bottom) / span) *
                  (size.height - 2 * _dotRadius),
        ),
    ];
    final stroke = Paint()
      ..color = EColors.accentGlow
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    for (var index = 1; index < offsets.length; index++) {
      canvas.drawLine(offsets[index - 1], offsets[index], stroke);
    }
    for (final offset in offsets) {
      canvas.drawCircle(
        offset,
        _dotRadius,
        Paint()..color = EColors.accentGlow,
      );
    }
  }

  @override
  bool shouldRepaint(_LinePainter old) =>
      _points != old._points || _bottom != old._bottom || _top != old._top;
}
