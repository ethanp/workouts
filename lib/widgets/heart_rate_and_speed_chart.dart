import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/models/heart_rate_sample.dart';
import 'package:workouts/models/heart_rate_summary.dart';
import 'package:workouts/models/hr_zone_time.dart';
import 'package:workouts/models/session_clock.dart';
import 'package:workouts/models/speed_sample.dart';
import 'package:workouts/theme/hr_zone_palette.dart';

import 'heart_rate_average_and_peak_marks.dart';

class const HeartRateAndSpeedChart({
  required final List<HeartRateSample> samples,
  final List<SpeedSample> speedSamples = const [],

  /// See [HeartRateSummary]: the stored average, when the workout has one.
  final num? recordedAverageBpm,

  /// For a session: the time axis is then session time, readings the clock did
  /// not count are left out, and the line breaks where readings stopped.
  /// Without it the axis is time since the first reading.
  final SessionClock? sessionClock,
}) extends StatelessWidget {
  /// A longer silence than this is drawn as a break, not a straight line.
  static const longestBridgedReadingGap = Duration(minutes: 1);

  @override
  Widget build(BuildContext context) {
    final List<HeartRateSample> plottedSamples = sessionClock == null
        ? samples
        : samples.whereL((sample) => sessionClock!.counts(sample.timestamp));
    if (plottedSamples.length < 2) {
      return Container(
        decoration: BoxDecoration(
          color: EColors.surface,
          borderRadius: BorderRadius.circular(ELayout.radiusSm),
          border: Border.all(color: EColors.border),
        ),
        child: Center(
          child: Text(
            plottedSamples.isEmpty
                ? 'No samples yet'
                : '${plottedSamples.first.bpm} BPM',
            style: EText.caption.copyWith(color: EColors.textTertiary),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: EColors.surface,
        borderRadius: BorderRadius.circular(ELayout.radiusSm),
        border: Border.all(color: EColors.border),
      ),
      child: CustomPaint(
        painter: _HeartRateAndSpeedPainter(
          samples: plottedSamples,
          speedSamples: speedSamples,
          sessionClock: sessionClock,
          summary: HeartRateSummary(
            plottedSamples,
            recordedAverageBpm: recordedAverageBpm,
          ),
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}

enum CardioChartSeries({required final Color color}) {
  heartRate(color: EColors.danger),
  speed(color: EColors.success),
}

class _HeartRateAndSpeedPainter({
  required final List<HeartRateSample> samples,
  required final List<SpeedSample> speedSamples,
  required final HeartRateSummary summary,
  required final SessionClock? sessionClock,
}) extends CustomPainter {
  static const _bpmAxisWidth = 38.0;
  static const _topPadding = HeartRateAverageAndPeakMarks.heightAbovePlot;
  static const _bottomAxisHeight = 22.0;
  static const _axisLabelFontSize = 10.0;

  @override
  void paint(Canvas canvas, Size size) {
    final timeDomain = _resolveTimeDomain();
    if (timeDomain == null) return;

    final plot = _ElapsedTimePlot(size: size, timeDomain: timeDomain);
    final heartRateScale = _heartRateScale();
    if (heartRateScale == null) return;

    _paintHeartRateZonesAndElapsedTimeAxes(canvas, plot, heartRateScale);
    _strokeSpeedOverElapsedTime(canvas, plot);
    _strokeHeartRateWithAverageAndPeak(canvas, plot, heartRateScale);
  }

  _TimeDomain? _resolveTimeDomain() {
    final sampleTimes = [
      ...samples.map((heartRateSample) => heartRateSample.timestamp),
      ...speedSamples.map((speedSample) => speedSample.timestamp),
    ];
    if (sampleTimes.isEmpty) return null;

    final DateTime firstSampleTime = sampleTimes.reduce(
      (earlierTime, laterTime) =>
          earlierTime.isBefore(laterTime) ? earlierTime : laterTime,
    );
    Duration elapsedAt(DateTime instant) =>
        sessionClock?.timeAt(instant) ?? instant.difference(firstSampleTime);
    final int durationMilliseconds = sampleTimes
        .map((sampleTime) => elapsedAt(sampleTime).inMilliseconds)
        .max;
    if (durationMilliseconds <= 0) return null;

    return _TimeDomain(
      elapsedAt: elapsedAt,
      durationMilliseconds: durationMilliseconds,
    );
  }

  _HeartRateScale? _heartRateScale() {
    if (samples.length < 2) return null;

    final minBpm = samples.map((sample) => sample.bpm).min;
    final maxBpm = samples.map((sample) => sample.bpm).max;
    final axisMinBpm = (minBpm / 10).floor() * 10;
    final axisMaxBpm = (maxBpm / 10).ceil() * 10;

    return _HeartRateScale(
      minBpm: axisMinBpm,
      maxBpm: axisMaxBpm <= axisMinBpm ? axisMinBpm + 10 : axisMaxBpm,
    );
  }

  void _paintHeartRateZonesAndElapsedTimeAxes(
    Canvas canvas,
    _ElapsedTimePlot plot,
    _HeartRateScale heartRateScale,
  ) {
    _paintHeartRateZonesAsFaintBands(canvas, plot, heartRateScale);

    final gridPaint = Paint()
      ..color = EColors.border.withValues(alpha: 0.6)
      ..strokeWidth = 0.5
      ..style = PaintingStyle.stroke;
    final axisPaint = Paint()
      ..color = EColors.textMuted.withValues(alpha: 0.5)
      ..strokeWidth = 1;

    for (final tickBpm in heartRateScale.tickBpms) {
      final gridLineY = plot.yForNormalizedValue(
        heartRateScale.normalize(tickBpm),
      );
      canvas.drawLine(
        Offset(plot.left, gridLineY),
        Offset(plot.right, gridLineY),
        gridPaint,
      );
      _paintElapsedTimeOrBpmLabel(
        canvas,
        '$tickBpm',
        Offset(plot.left - 6, gridLineY),
        textAlign: TextAlign.right,
        anchor: _LabelAnchor.centerRight,
      );
      _paintElapsedTimeOrBpmLabel(
        canvas,
        '$tickBpm',
        Offset(plot.right + 6, gridLineY),
        anchor: _LabelAnchor.centerLeft,
      );
    }

    canvas.drawLine(
      Offset(plot.left, plot.bottom),
      Offset(plot.right, plot.bottom),
      axisPaint,
    );
    for (final edgeX in [plot.left, plot.right]) {
      canvas.drawLine(
        Offset(edgeX, plot.top),
        Offset(edgeX, plot.bottom),
        axisPaint,
      );
    }

    _paintElapsedTimeTickMarks(canvas, plot, axisPaint);
    _paintElapsedTimeLabels(canvas, plot);
  }

  void _paintHeartRateZonesAsFaintBands(
    Canvas canvas,
    _ElapsedTimePlot plot,
    _HeartRateScale heartRateScale,
  ) {
    for (
      var zoneIndex = 0;
      zoneIndex < HrZonePalette.zoneColors.length;
      zoneIndex++
    ) {
      final zoneBand = heartRateScale.visibleZoneBand(zoneIndex);
      if (zoneBand == null) continue;

      final bandTop = plot.yForNormalizedValue(
        heartRateScale.normalize(zoneBand.upperBpm),
      );
      final bandBottom = plot.yForNormalizedValue(
        heartRateScale.normalize(zoneBand.lowerBpm),
      );
      final bandRect = Rect.fromLTRB(
        plot.left,
        bandTop,
        plot.right,
        bandBottom,
      );
      canvas.drawRect(
        bandRect,
        Paint()
          ..color = HrZonePalette.zoneColors[zoneIndex].withValues(alpha: 0.08),
      );
    }
  }

  void _paintElapsedTimeLabels(Canvas canvas, _ElapsedTimePlot plot) {
    for (final elapsedTick in plot.elapsedTimeTicks) {
      final anchor = switch (elapsedTick.position) {
        _ElapsedTickPosition.start => _LabelAnchor.topLeft,
        _ElapsedTickPosition.middle => _LabelAnchor.topCenter,
        _ElapsedTickPosition.end => _LabelAnchor.topRight,
      };
      final textAlign = elapsedTick.position == _ElapsedTickPosition.end
          ? TextAlign.right
          : TextAlign.center;
      _paintElapsedTimeOrBpmLabel(
        canvas,
        Duration(milliseconds: elapsedTick.elapsedMilliseconds)
            .formattedElapsed,
        Offset(elapsedTick.x, plot.bottom + 7),
        textAlign: textAlign,
        anchor: anchor,
      );
    }
  }

  void _paintElapsedTimeTickMarks(
    Canvas canvas,
    _ElapsedTimePlot plot,
    Paint axisPaint,
  ) {
    for (final elapsedTick in plot.elapsedTimeTicks) {
      if (elapsedTick.position != _ElapsedTickPosition.middle) continue;
      canvas.drawLine(
        Offset(elapsedTick.x, plot.bottom),
        Offset(elapsedTick.x, plot.bottom + 4),
        axisPaint,
      );
    }
  }

  void _paintElapsedTimeOrBpmLabel(
    Canvas canvas,
    String text,
    Offset anchorPoint, {
    TextAlign textAlign = TextAlign.left,
    required _LabelAnchor anchor,
  }) {
    final textPainter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: EColors.textMuted,
          fontSize: _axisLabelFontSize,
        ).inChartFont,
      ),
      textAlign: textAlign,
      textDirection: TextDirection.ltr,
    )..layout();

    final labelOffset = switch (anchor) {
      _LabelAnchor.centerRight => Offset(
        anchorPoint.dx - textPainter.width,
        anchorPoint.dy - textPainter.height / 2,
      ),
      _LabelAnchor.centerLeft => Offset(
        anchorPoint.dx,
        anchorPoint.dy - textPainter.height / 2,
      ),
      _LabelAnchor.topLeft => anchorPoint,
      _LabelAnchor.topCenter => Offset(
        anchorPoint.dx - textPainter.width / 2,
        anchorPoint.dy,
      ),
      _LabelAnchor.topRight => Offset(
        anchorPoint.dx - textPainter.width,
        anchorPoint.dy,
      ),
    };
    textPainter.paint(canvas, labelOffset);
  }

  /// Every sample is drawn as recorded: averaging neighbors would lower the
  /// line's highest point below the maximum it is labeled with.
  void _strokeHeartRateWithAverageAndPeak(
    Canvas canvas,
    _ElapsedTimePlot plot,
    _HeartRateScale heartRateScale,
  ) {
    Offset pointOf(HeartRateSample sample) => Offset(
      plot.xForTime(sample.timestamp),
      plot.yForNormalizedValue(heartRateScale.normalize(sample.bpm)),
    );

    final heartRatePath = Path();
    final Iterable<List<HeartRateSample>> unbrokenRuns = sessionClock == null
        ? [samples]
        : samples.splitBetween(
            (earlier, later) =>
                plot.timeDomain.elapsedAt(later.timestamp) -
                    plot.timeDomain.elapsedAt(earlier.timestamp) >
                HeartRateAndSpeedChart.longestBridgedReadingGap,
          );
    for (final run in unbrokenRuns) {
      heartRatePath.addPolygon(run.mapL(pointOf), false);
    }
    canvas.drawPath(
      heartRatePath,
      Paint()
        ..color = CardioChartSeries.heartRate.color
        ..strokeWidth = 1.5
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke,
    );
    HeartRateAverageAndPeakMarks(
      plotArea: Rect.fromLTRB(plot.left, plot.top, plot.right, plot.bottom),
      heartRateLine: samples.mapL(pointOf),
      peak: pointOf(summary.peak),
      peakBpm: summary.peak.bpm,
      averageY: plot.yForNormalizedValue(
        heartRateScale.normalize(summary.averageBpm),
      ),
      averageBpm: summary.averageBpm,
      color: CardioChartSeries.heartRate.color,
    ).paint(canvas);
  }

  void _strokeSpeedOverElapsedTime(Canvas canvas, _ElapsedTimePlot plot) {
    if (speedSamples.length < 2) return;

    final minSpeed = speedSamples
        .map((speedSample) => speedSample.speedKmh)
        .min;
    final maxSpeed = speedSamples
        .map((speedSample) => speedSample.speedKmh)
        .max;
    final speedRange = (maxSpeed - minSpeed).clamp(0.1, double.infinity);

    final speedPaint = Paint()
      ..color = CardioChartSeries.speed.color.withValues(alpha: 0.8)
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;

    final speedPath = Path();
    for (
      var sampleIndex = 0;
      sampleIndex < speedSamples.length;
      sampleIndex++
    ) {
      final speedSample = speedSamples[sampleIndex];
      final pointX = plot.xForTime(speedSample.timestamp);
      final normalizedSpeed = (speedSample.speedKmh - minSpeed) / speedRange;
      final pointY = plot.yForNormalizedValue(normalizedSpeed);
      if (sampleIndex == 0) {
        speedPath.moveTo(pointX, pointY);
      } else {
        speedPath.lineTo(pointX, pointY);
      }
    }
    canvas.drawPath(speedPath, speedPaint);
  }

  @override
  bool shouldRepaint(covariant _HeartRateAndSpeedPainter oldDelegate) {
    return oldDelegate.samples != samples ||
        oldDelegate.speedSamples != speedSamples ||
        oldDelegate.sessionClock?.stoppedAt != sessionClock?.stoppedAt ||
        oldDelegate.sessionClock?.uncountedStretches !=
            sessionClock?.uncountedStretches ||
        oldDelegate.summary.averageBpm != summary.averageBpm;
  }
}

enum _LabelAnchor() {
  centerRight,
  centerLeft,
  topLeft,
  topCenter,
  topRight,
}

enum _ElapsedTickPosition() {
  start,
  middle,
  end,
}

class const _ElapsedTimeTick({
  required final double x,
  required final int elapsedMilliseconds,
  required final _ElapsedTickPosition position,
});

class _ElapsedTimePlot({
  required Size size,
  required final _TimeDomain timeDomain,
}) {
  this {
    left = _HeartRateAndSpeedPainter._bpmAxisWidth;
    right = size.width - _HeartRateAndSpeedPainter._bpmAxisWidth;
    top = _HeartRateAndSpeedPainter._topPadding;
    bottom = size.height - _HeartRateAndSpeedPainter._bottomAxisHeight;
    width = right - left;
    height = bottom - top;
  }

  static const _minuteMilliseconds = 60 * 1000;
  static const _minimumElapsedLabelGapWidth = 44.0;

  late final double left;
  late final double right;
  late final double top;
  late final double bottom;
  late final double width;
  late final double height;

  double xForTime(DateTime sampleTime) {
    return left + timeDomain.normalizedTime(sampleTime) * width;
  }

  double xForElapsedMilliseconds(int elapsedMilliseconds) {
    return left + elapsedMilliseconds / timeDomain.durationMilliseconds * width;
  }

  double yForNormalizedValue(double normalizedValue) {
    return bottom - normalizedValue.clamp(0.0, 1.0) * height;
  }

  List<_ElapsedTimeTick> get elapsedTimeTicks {
    final maxLabelCount = (width / 70).round().clamp(3, 6);
    final elapsedTimeTicks = <_ElapsedTimeTick>[
      _ElapsedTimeTick(
        x: left,
        elapsedMilliseconds: 0,
        position: _ElapsedTickPosition.start,
      ),
    ];

    final minuteStep = _minuteStepFor(maxLabelCount);
    for (
      var elapsedMinutes = minuteStep;
      elapsedMinutes * _minuteMilliseconds < timeDomain.durationMilliseconds;
      elapsedMinutes += minuteStep
    ) {
      final elapsedMilliseconds = elapsedMinutes * _minuteMilliseconds;
      final tickX = xForElapsedMilliseconds(elapsedMilliseconds);
      if (right - tickX < _minimumElapsedLabelGapWidth) continue;
      elapsedTimeTicks.add(
        _ElapsedTimeTick(
          x: tickX,
          elapsedMilliseconds: elapsedMilliseconds,
          position: _ElapsedTickPosition.middle,
        ),
      );
    }

    elapsedTimeTicks.add(
      _ElapsedTimeTick(
        x: right,
        elapsedMilliseconds: timeDomain.durationMilliseconds,
        position: _ElapsedTickPosition.end,
      ),
    );
    return elapsedTimeTicks;
  }

  int _minuteStepFor(int maxLabelCount) {
    for (final minuteStep in EChartValueScale.clockMinuteSteps) {
      final stepMilliseconds = minuteStep * _minuteMilliseconds;
      final middleLabelCount =
          (timeDomain.durationMilliseconds - 1) ~/ stepMilliseconds;
      if (middleLabelCount + 2 <= maxLabelCount) return minuteStep;
    }

    return EChartValueScale.clockMinuteSteps.last;
  }
}

class const _HeartRateScale({
  required final int minBpm,
  required final int maxBpm,
}) {
  List<int> get tickBpms {
    final bpmRange = maxBpm - minBpm;
    final tickStep = bpmRange <= 30 ? 10 : 20;
    final ticks = <int>[];
    for (var tickBpm = minBpm; tickBpm <= maxBpm; tickBpm += tickStep) {
      ticks.add(tickBpm);
    }
    if (ticks.last != maxBpm) ticks.add(maxBpm);
    return ticks;
  }

  double normalize(num bpm) {
    final bpmRange = maxBpm - minBpm;
    if (bpmRange <= 0) return 0.5;
    return (bpm - minBpm) / bpmRange;
  }

  _VisibleHeartRateZoneBand? visibleZoneBand(int zoneIndex) {
    final rawLowerBpm = HrZone.values[zoneIndex].lowerBpm;
    final rawUpperBpm = zoneIndex == HrZonePalette.zoneColors.length - 1
        ? math.max(maxBpm, HrZone.values[zoneIndex].upperBpm)
        : HrZone.values[zoneIndex].upperBpm;

    final visibleLowerBpm = math.max(minBpm, rawLowerBpm);
    final visibleUpperBpm = math.min(maxBpm, rawUpperBpm);
    if (visibleUpperBpm <= visibleLowerBpm) return null;

    return _VisibleHeartRateZoneBand(
      lowerBpm: visibleLowerBpm,
      upperBpm: visibleUpperBpm,
    );
  }
}

class const _VisibleHeartRateZoneBand({
  required final int lowerBpm,
  required final int upperBpm,
});

class const _TimeDomain({
  required final Duration Function(DateTime instant) elapsedAt,
  required final int durationMilliseconds,
}) {
  double normalizedTime(DateTime sampleTime) {
    return elapsedAt(sampleTime).inMilliseconds / durationMilliseconds;
  }
}
