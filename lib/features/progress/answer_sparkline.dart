import 'package:ethan_ui/ethan_ui.dart';
import 'package:material_ui/material_ui.dart';

/// A value at [across], 0 the left edge and 1 the right.
class const SparklinePoint({
  required final double across,
  required final double value,
});

/// The shape of a trend, without axes. The charts with their numbers are on
/// the evidence screens.
class const AnswerSparkline(
  final List<SparklinePoint> _points, {
  required final double bottom,
  required final double top,
}) extends StatelessWidget {
  static const height = 34.0;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    width: double.infinity,
    child: CustomPaint(painter: _LinePainter(_points, bottom, top)),
  );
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
