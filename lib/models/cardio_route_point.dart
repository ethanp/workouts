import 'dart:math' as math;

import 'package:ethan_utils/ethan_utils.dart';
import 'package:workouts/models/cardio_best_effort.dart';
import 'package:workouts/models/distance_bucket.dart';

class const CardioRoutePoint({
  required final String id,
  required final String workoutId,
  required final int pointIndex,
  required final double latitude,
  required final double longitude,
  final double? altitudeMeters,
  final DateTime? recordedAt,
  final DateTime? createdAt,
  final DateTime? updatedAt,
}) {
  factory fromHealthKit({
    required String workoutId,
    required int pointIndex,
    required double latitude,
    required double longitude,
    required double? altitudeMeters,
    required DateTime? recordedAt,
  }) {
    return CardioRoutePoint(
      id: 'hk-route-$workoutId-$pointIndex',
      workoutId: workoutId,
      pointIndex: pointIndex,
      latitude: latitude,
      longitude: longitude,
      altitudeMeters: altitudeMeters,
      recordedAt: recordedAt,
    );
  }

  factory fromRow(Map<String, dynamic> routePointRow) {
    return CardioRoutePoint(
      id: routePointRow['id'] as String,
      workoutId: routePointRow['workout_id'] as String,
      pointIndex: (routePointRow['point_index'] as int?) ?? 0,
      latitude: _asDouble(routePointRow['lat']) ?? 0,
      longitude: _asDouble(routePointRow['lng']) ?? 0,
      altitudeMeters: _asDouble(routePointRow['altitude_meters']),
      recordedAt: _asDateTime(routePointRow['timestamp']),
      createdAt: _asDateTime(routePointRow['created_at']),
      updatedAt: _asDateTime(routePointRow['updated_at']),
    );
  }

  double metersTo(CardioRoutePoint other) {
    const earthRadius = 6371000.0;
    final phi1 = latitude.deg2rad;
    final phi2 = other.latitude.deg2rad;
    final dPhi = (other.latitude - latitude).deg2rad;
    final dLambda = (other.longitude - longitude).deg2rad;
    final haversine =
        math.sin(dPhi / 2) * math.sin(dPhi / 2) +
        math.cos(phi1) *
            math.cos(phi2) *
            math.sin(dLambda / 2) *
            math.sin(dLambda / 2);
    return earthRadius *
        2 *
        math.atan2(math.sqrt(haversine), math.sqrt(1 - haversine));
  }
}

extension CardioRouteVehicleRide on List<CardioRoutePoint> {
  static const _sustained = Duration(seconds: 30);
  static const _onsetReading = Duration(seconds: 5);
  static const _shortestOuting = Duration(minutes: 2);

  /// When the recording first moves faster than [vehicleSpeed] (meters per
  /// second) for half a minute, or null if it never does. Both halves of that
  /// half minute must be that fast, so one GPS jump does not count. Also null
  /// when that happens in the first two minutes: cutting there would leave
  /// nothing of the outing.
  DateTime? vehicleRideStart(double vehicleSpeed) {
    final timedPoints = [
      for (final point in this)
        if (point.recordedAt != null) point,
    ]..sort((left, right) => left.recordedAt!.compareTo(right.recordedAt!));
    bool isFaster(int from, int to) {
      final elapsed = timedPoints[to].recordedAt!.difference(
        timedPoints[from].recordedAt!,
      );
      return elapsed > Duration.zero &&
          timedPoints[from].metersTo(timedPoints[to]) /
                  (elapsed.inMilliseconds / 1000) >
              vehicleSpeed;
    }

    int firstAfter(int from, Duration span) {
      var later = from;
      while (later < timedPoints.length &&
          timedPoints[later].recordedAt!.difference(
                timedPoints[from].recordedAt!,
              ) <
              span) {
        later++;
      }
      return later;
    }

    for (var start = 0; start < timedPoints.length; start++) {
      final end = firstAfter(start, _sustained);
      if (end == timedPoints.length) return null;
      final middle = firstAfter(start, _sustained ~/ 2);
      if (!isFaster(start, middle) || !isFaster(middle, end)) continue;
      var onset = start;
      while (onset < middle &&
          !isFaster(onset, firstAfter(onset, _onsetReading))) {
        onset++;
      }
      final onsetAt = timedPoints[onset].recordedAt!;
      if (onsetAt.difference(timedPoints.first.recordedAt!) < _shortestOuting) {
        return null;
      }
      return onsetAt;
    }
    return null;
  }
}

extension CardioRouteBestEfforts on List<CardioRoutePoint> {
  List<CardioBestEffort> get bestEfforts => _RouteBestEfforts(this).compute();
}

class _RouteBestEfforts {
  const _RouteBestEfforts(this.routePoints);

  final List<CardioRoutePoint> routePoints;

  List<CardioBestEffort> compute() {
    final timedPoints = _timedPointsSortedByTime();
    if (timedPoints.length < 2) return const [];

    final cumulativeMeters = _cumulativeDistances(timedPoints);
    final totalDistance = cumulativeMeters.last;

    final bestEfforts = <CardioBestEffort>[];
    for (final bucket in DistanceBucket.values) {
      if (totalDistance < bucket.meters) continue;
      final elapsedSeconds = _fastestWindow(
        timedPoints,
        cumulativeMeters,
        bucket.meters,
      );
      if (elapsedSeconds != null) {
        bestEfforts.add(
          CardioBestEffort(bucket: bucket, elapsedSeconds: elapsedSeconds),
        );
      }
    }
    return bestEfforts;
  }

  List<CardioRoutePoint> _timedPointsSortedByTime() {
    return routePoints
        .where((routePoint) => routePoint.recordedAt != null)
        .toList()
      ..sort(
        (firstPoint, secondPoint) =>
            firstPoint.recordedAt!.compareTo(secondPoint.recordedAt!),
      );
  }

  List<double> _cumulativeDistances(List<CardioRoutePoint> points) {
    final cumulative = List<double>.filled(points.length, 0.0);
    for (var pointIndex = 1; pointIndex < points.length; pointIndex++) {
      cumulative[pointIndex] =
          cumulative[pointIndex - 1] +
          points[pointIndex - 1].metersTo(points[pointIndex]);
    }
    return cumulative;
  }

  double? _fastestWindow(
    List<CardioRoutePoint> points,
    List<double> cumulativeMeters,
    double targetMeters,
  ) {
    double? bestSeconds;
    var start = 0;

    for (var end = 1; end < points.length; end++) {
      while (cumulativeMeters[end] - cumulativeMeters[start + 1] >=
          targetMeters) {
        start++;
      }

      final windowDistance = cumulativeMeters[end] - cumulativeMeters[start];
      if (windowDistance < targetMeters) continue;

      final windowSeconds =
          points[end].recordedAt!
              .difference(points[start].recordedAt!)
              .inMilliseconds /
          1000.0;
      if (windowSeconds <= 0) continue;

      if (bestSeconds == null || windowSeconds < bestSeconds) {
        bestSeconds = windowSeconds;
      }
    }

    return bestSeconds;
  }
}

double? _asDouble(Object? rawValue) {
  if (rawValue == null) return null;
  if (rawValue is num) return rawValue.toDouble();
  return double.tryParse('$rawValue');
}

DateTime? _asDateTime(Object? rawValue) {
  final String? maybeDateTime = rawValue as String?;
  return maybeDateTime == null ? null : DateTime.tryParse(maybeDateTime);
}
