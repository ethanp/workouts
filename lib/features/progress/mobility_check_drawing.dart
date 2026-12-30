import 'dart:math' as math;
import 'dart:ui' show PathMetric;

import 'package:ethan_ui/ethan_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/features/progress/mobility_check.dart';

/// The position of a check as a line figure. Purple marks what to watch and
/// which way to move; dashes show where the movement starts.
class const MobilityCheckDrawing(final MobilityCheck check)
    extends StatelessWidget {
  static const _size = 116.0;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: _size,
    child: CustomPaint(painter: _FigurePainter(check)),
  );
}

/// Coordinates run from 0 to 100 in both directions.
class const _FigurePainter(final MobilityCheck check) extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100, size.height / 100);
    final figure = _Figure(canvas);
    switch (check) {
      case MobilityCheck.posture:
        _standSideOn(figure);
      case MobilityCheck.overhead:
        _reachUpTheWall(figure);
      case MobilityCheck.opening:
        _slideIntoWideV(figure);
      case MobilityCheck.turn:
        _turnSeatedFromAbove(figure);
      case MobilityCheck.kneeToWall:
        _bendKneeToWall(figure);
    }
  }

  void _standSideOn(_Figure figure) => figure
    ..surface(const [Offset(15, 93), Offset(85, 93)])
    ..start(const [Offset(50, 3), Offset(50, 92)])
    ..body(const [Offset(50, 25), Offset(48, 42), Offset(50, 56)])
    ..body(const [Offset(50, 56), Offset(51, 74), Offset(49, 91)])
    ..body(const [Offset(49, 91), Offset(59, 91)])
    ..body(const [Offset(50, 30), Offset(47, 44), Offset(52, 57)])
    ..head(const Offset(51, 16))
    ..watch(const Offset(50, 16))
    ..watch(const Offset(50, 30))
    ..watch(const Offset(50, 56));

  void _reachUpTheWall(_Figure figure) => figure
    ..surface(const [Offset(24, 2), Offset(24, 93), Offset(88, 93)])
    ..start(const [Offset(30, 43), Offset(64, 43)])
    ..move(const Offset(62, 34), const Offset(54, 12), const Offset(36, 8))
    ..body(const [Offset(30, 43), Offset(27, 7)])
    ..body(const [Offset(29, 38), Offset(28, 54), Offset(29, 66)])
    ..body(const [Offset(29, 66), Offset(34, 79), Offset(36, 91)])
    ..body(const [Offset(36, 91), Offset(46, 91)])
    ..head(const Offset(33, 29))
    ..watch(const Offset(27, 7))
    ..watch(const Offset(28, 57));

  void _slideIntoWideV(_Figure figure) {
    for (final side in [-1.0, 1.0]) {
      Offset at(double across, double down) => Offset(50 + side * across, down);
      figure
        ..start([at(12, 38), at(46, 38)])
        ..move(at(46, 33), at(46, 22), at(39, 15))
        ..body([at(0, 36), at(12, 38), at(24, 25), at(35, 13)])
        ..body([at(0, 66), at(8, 68), at(11, 84)])
        ..body([at(11, 84), at(9, 92)])
        ..watch(at(24, 25))
        ..watch(at(35, 13));
    }
    figure
      ..body(const [Offset(50, 32), Offset(50, 66)])
      ..head(const Offset(50, 23));
  }

  void _turnSeatedFromAbove(_Figure figure) {
    const middle = Offset(44, 68);
    Offset around(double degrees, double reach) =>
        middle + Offset.fromDirection((degrees - 90) * math.pi / 180, reach);
    figure
      ..surface(const [
        Offset(18, 52),
        Offset(70, 52),
        Offset(70, 96),
        Offset(18, 96),
        Offset(18, 52),
      ])
      ..start([around(0, 14), around(0, 64)])
      ..start([around(45, 14), around(45, 58)])
      ..body(const [Offset(33, 60), Offset(33, 28)])
      ..body(const [Offset(55, 60), Offset(55, 28)])
      ..move(around(6, 58), around(24, 63), around(40, 56))
      ..body([around(-45, 23), around(135, 23)])
      ..head(middle)
      ..body([around(45, 9), around(45, 12)])
      ..watch(const Offset(33, 28))
      ..watch(const Offset(55, 28))
      ..label('45°', const Offset(92, 20));
  }

  void _bendKneeToWall(_Figure figure) => figure
    ..surface(const [Offset(14, 2), Offset(14, 87), Offset(96, 87)])
    ..body(const [Offset(50, 40), Offset(17, 49), Offset(47, 80)])
    ..body(const [Offset(51, 85), Offset(32, 85)])
    ..body(const [Offset(47, 80), Offset(51, 85)])
    ..body(const [Offset(50, 40), Offset(66, 62), Offset(86, 80)])
    ..body(const [Offset(86, 80), Offset(76, 85)])
    ..body(const [Offset(50, 40), Offset(46, 20)])
    ..body(const [Offset(46, 24), Offset(32, 30), Offset(16, 24)])
    ..head(const Offset(45, 11))
    ..watch(const Offset(17, 49))
    ..watch(const Offset(51, 85))
    ..measured(const Offset(14, 94), const Offset(32, 94));

  @override
  bool shouldRepaint(_FigurePainter oldDelegate) => check != oldDelegate.check;
}

class _Figure(final Canvas _canvas) {
  static const _headRadius = 7.5;

  Paint _line(Color color, double width) => Paint()
    ..color = color
    ..strokeWidth = width
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  void surface(List<Offset> points) => _canvas.drawPath(
    Path()..addPolygon(points, false),
    _line(EColors.textMuted, 1.5),
  );

  void body(List<Offset> points) => _canvas.drawPath(
    Path()..addPolygon(points, false),
    _line(EColors.textPrimary, 4),
  );

  void head(Offset center) => _canvas
    ..drawCircle(center, _headRadius, Paint()..color = EColors.surface)
    ..drawCircle(center, _headRadius, _line(EColors.textPrimary, 3));

  void start(List<Offset> points) {
    final paint = _line(EColors.textMuted, 1.5);
    for (final PathMetric stretch
        in (Path()..addPolygon(points, false)).computeMetrics()) {
      for (double along = 0; along < stretch.length; along += 6) {
        _canvas.drawPath(stretch.extractPath(along, along + 2.5), paint);
      }
    }
  }

  void move(Offset from, Offset through, Offset to) {
    final paint = _line(EColors.accent, 2);
    _canvas.drawPath(
      Path()
        ..moveTo(from.dx, from.dy)
        ..quadraticBezierTo(through.dx, through.dy, to.dx, to.dy),
      paint,
    );
    _arrowTip(to, (to - through).direction, paint);
  }

  void measured(Offset from, Offset to) {
    final paint = _line(EColors.accent, 2);
    _canvas.drawLine(from, to, paint);
    _arrowTip(from, (from - to).direction, paint);
    _arrowTip(to, (to - from).direction, paint);
  }

  void _arrowTip(Offset tip, double direction, Paint paint) {
    for (final turn in [2.5, -2.5]) {
      _canvas.drawLine(
        tip,
        tip + Offset.fromDirection(direction + turn, 5),
        paint,
      );
    }
  }

  void watch(Offset point) =>
      _canvas.drawCircle(point, 3.2, Paint()..color = EColors.accent);

  void label(String text, Offset center) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: EText.caption.copyWith(fontSize: 10, color: EColors.textMuted),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(_canvas, center - painter.size.center(Offset.zero));
    painter.dispose();
  }
}
