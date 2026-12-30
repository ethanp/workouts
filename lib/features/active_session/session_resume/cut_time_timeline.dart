import 'package:collection/collection.dart';
import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/models/heart_rate_sample.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/widgets/heart_rate_and_speed_chart.dart';

/// The session from start to now with its heart rate, the part to be cut
/// shaded. Tapping or dragging moves where the cut starts.
class const CutTimeTimeline({
  required final Session session,
  required final List<HeartRateSample> heartRateSamples,
  required final DateTime now,
  required final DateTime since,
  required final ValueChanged<DateTime> onInstantScrubbed,
}) extends StatelessWidget {
  static const _height = 88.0;

  DateTime get _end => session.clockEndAt(now);

  @override
  Widget build(BuildContext context) => Column(
    children: [
      LayoutBuilder(
        builder: (context, constraints) {
          void scrubTo(Offset position) => onInstantScrubbed(
            session.startedAt.add(
              _end.difference(session.startedAt) *
                  (position.dx / constraints.maxWidth).clamp(0, 1),
            ),
          );
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (details) => scrubTo(details.localPosition),
            onHorizontalDragUpdate: (details) => scrubTo(details.localPosition),
            child: CustomPaint(
              size: Size(constraints.maxWidth, _height),
              painter: _ShadedCutPainter(
                session: session,
                heartRateSamples: heartRateSamples,
                end: _end,
                since: since,
              ),
            ),
          );
        },
      ),
      ELayout.vSpace.xs,
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _timeLabel(session.startedAt.clockTime()),
          _timeLabel(session.isPaused ? 'Paused' : 'Now'),
        ],
      ),
    ],
  );

  Widget _timeLabel(String words) =>
      Text(words, style: EText.caption.copyWith(color: EColors.textTertiary));
}

class _ShadedCutPainter({
  required final Session session,
  required final List<HeartRateSample> heartRateSamples,
  required final DateTime end,
  required final DateTime since,
}) extends CustomPainter {
  static const _handleRadius = 6.0;
  static const _verticalInset = 10.0;

  @override
  void paint(Canvas canvas, Size size) {
    final Duration span = end.difference(session.startedAt);
    if (span <= Duration.zero) return;
    double xAt(DateTime instant) =>
        size.width *
        (instant.difference(session.startedAt).inMilliseconds /
                span.inMilliseconds)
            .clamp(0, 1);

    final frame = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(ELayout.radiusSm),
    );
    canvas.drawRRect(frame, Paint()..color = EColors.surface);
    canvas.save();
    canvas.clipRRect(frame);
    for (final stretch in session.uncountedStretches) {
      canvas.drawRect(
        Rect.fromLTRB(xAt(stretch.from), 0, xAt(stretch.to), size.height),
        Paint()..color = EColors.background,
      );
    }
    _strokeHeartRate(canvas, size, xAt);
    _shadeCutWithHandle(canvas, size, xAt(since));
    canvas.restore();
  }

  void _strokeHeartRate(
    Canvas canvas,
    Size size,
    double Function(DateTime instant) xAt,
  ) {
    final sessionSamples = heartRateSamples.whereL(
      (sample) =>
          session.clock.counts(sample.timestamp) &&
          !sample.timestamp.isAfter(end),
    );
    if (sessionSamples.length < 2) return;
    final int lowest = sessionSamples.map((sample) => sample.bpm).min;
    final int range = sessionSamples.map((sample) => sample.bpm).max - lowest;
    final double plotHeight = size.height - _verticalInset * 2;
    final trace = Path();
    for (final run in sessionSamples.splitBetween(
      (earlier, later) =>
          later.timestamp.difference(earlier.timestamp) >
          HeartRateAndSpeedChart.longestBridgedReadingGap,
    )) {
      trace.addPolygon([
        for (final sample in run)
          Offset(
            xAt(sample.timestamp),
            _verticalInset +
                plotHeight *
                    (1 - (range == 0 ? 0.5 : (sample.bpm - lowest) / range)),
          ),
      ], false);
    }
    canvas.drawPath(
      trace,
      Paint()
        ..color = CardioChartSeries.heartRate.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  void _shadeCutWithHandle(Canvas canvas, Size size, double cutX) {
    canvas.drawRect(
      Rect.fromLTRB(cutX, 0, size.width, size.height),
      Paint()..color = EColors.warning.withValues(alpha: 0.25),
    );
    final handle = Paint()
      ..color = EColors.warning
      ..strokeWidth = 2;
    canvas.drawLine(Offset(cutX, 0), Offset(cutX, size.height), handle);
    canvas.drawCircle(
      Offset(
        cutX.clamp(_handleRadius, size.width - _handleRadius),
        size.height / 2,
      ),
      _handleRadius,
      handle,
    );
  }

  @override
  bool shouldRepaint(_ShadedCutPainter oldPainter) =>
      since != oldPainter.since ||
      session != oldPainter.session ||
      heartRateSamples != oldPainter.heartRateSamples;
}
