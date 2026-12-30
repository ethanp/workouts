import 'package:collection/collection.dart';
import 'package:workouts/models/exercise_history_entry.dart';
import 'package:workouts/models/exercise_set_metrics.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/models/weight.dart';
import 'package:workouts/models/workout_exercise.dart';

/// One session's worth of progress for a single exercise: the heaviest /
/// best single set ([topSet]) and the cumulative work done ([volume]). For an
/// exercise that works the sides apart or in turn, both are for one side.
///
/// The numeric meaning of both fields depends on the exercise's set metrics
/// style: for weighted exercises they are weights/tonnage in display units
/// (lb or kg), for rep-based they are counts, for time-based they are
/// seconds. [ExerciseProgressMetrics] is the single source of truth for
/// that mapping.
class const ExerciseProgressPoint({
  required final DateTime date,
  required final double topSet,
  required final double volume,
});

/// Pure logic that turns a list of [ExerciseHistoryEntry] into trend
/// points and formats their values for chart axes / legends. Auto-picks
/// the right notion of "top set" and "volume" from the exercise's set
/// metrics style so callers don't need to branch.
class const ExerciseProgressMetrics(final WorkoutExercise exercise) {
  ExerciseSetMetricsStyle get _style => exercise.setMetrics.style;

  /// One point per [entries] item, sorted oldest-first so the trend chart
  /// renders left-to-right chronologically. Entries that produced no
  /// meaningful values (e.g. a weighted exercise where every set lacked
  /// weight) are dropped.
  List<ExerciseProgressPoint> pointsFromHistory(
    List<ExerciseHistoryEntry> entries,
  ) {
    final points = <ExerciseProgressPoint>[];
    for (final entry in entries) {
      final point = _pointForEntry(entry);
      if (point != null) points.add(point);
    }
    points.sort((a, b) => a.date.compareTo(b.date));
    return points;
  }

  ExerciseProgressPoint? _pointForEntry(ExerciseHistoryEntry entry) {
    final topSet = _topSetValue(entry.sets);
    final volume = _volumeValue(entry.sets);
    if (topSet == null && volume == null) return null;
    return ExerciseProgressPoint(
      date: entry.completedAt,
      topSet: topSet ?? 0,
      volume: volume ?? 0,
    );
  }

  /// Planned and logged numbers are per side unless both sides work together.
  String get volumeLabel =>
      exercise.sidedness == Sidedness.together ? 'Volume' : 'Volume each side';

  String formatTopSet(double value) => switch (_style) {
    ExerciseSetMetricsStyle.repsAndWeight => _formatWeight(value),
    ExerciseSetMetricsStyle.repsOnly ||
    ExerciseSetMetricsStyle.repsAndDuration => '${value.round()} reps',
    ExerciseSetMetricsStyle.durationOnly => _formatSeconds(value),
  };

  String formatVolume(double value) => switch (_style) {
    ExerciseSetMetricsStyle.repsAndWeight => _formatWeight(value),
    ExerciseSetMetricsStyle.repsOnly ||
    ExerciseSetMetricsStyle.repsAndDuration => '${_formatAmount(value)} reps',
    ExerciseSetMetricsStyle.durationOnly => _formatSeconds(value),
  };

  double? _topSetValue(List<SessionSetLog> logs) {
    return switch (_style) {
      ExerciseSetMetricsStyle.repsAndWeight => _maxWeightDisplay(logs),
      ExerciseSetMetricsStyle.repsOnly ||
      ExerciseSetMetricsStyle.repsAndDuration => _maxRepsInSingleSet(logs),
      ExerciseSetMetricsStyle.durationOnly => _maxDurationSeconds(logs),
    };
  }

  double? _volumeValue(List<SessionSetLog> logs) {
    return switch (_style) {
      ExerciseSetMetricsStyle.repsAndWeight => _sumOverSets(logs, _tonnage),
      ExerciseSetMetricsStyle.repsOnly ||
      ExerciseSetMetricsStyle.repsAndDuration => _sumOverSets(
        logs,
        (log) => log.reps?.toDouble(),
      ),
      ExerciseSetMetricsStyle.durationOnly => _sumOverSets(
        logs,
        (log) => log.duration?.inSeconds.toDouble(),
      ),
    };
  }

  double? _maxWeightDisplay(List<SessionSetLog> logs) {
    double? best;
    for (final log in logs) {
      final weight = log.weight;
      if (weight == null) continue;
      final displayValue = _weightInDisplayUnit(weight);
      if (best == null || displayValue > best) best = displayValue;
    }
    return best;
  }

  double? _maxRepsInSingleSet(List<SessionSetLog> logs) {
    int? best;
    for (final log in logs) {
      final reps = log.reps;
      if (reps == null) continue;
      if (best == null || reps > best) best = reps;
    }
    return best?.toDouble();
  }

  double? _maxDurationSeconds(List<SessionSetLog> logs) {
    int? best;
    for (final log in logs) {
      final seconds = log.duration?.inSeconds;
      if (seconds == null) continue;
      if (best == null || seconds > best) best = seconds;
    }
    return best?.toDouble();
  }

  /// Adds up each set once. The two sides of a set are logged alike, so the
  /// first speaks for both.
  double? _sumOverSets(
    List<SessionSetLog> logs,
    double? Function(SessionSetLog log) amountOf,
  ) {
    final amounts = logs
        .where((log) => log.setIndex % exercise.sidedness.logsPerSet == 0)
        .map(amountOf)
        .nonNulls;
    return amounts.isEmpty ? null : amounts.sum;
  }

  double? _tonnage(SessionSetLog log) {
    final weight = log.weight;
    final reps = log.reps;
    if (weight == null || reps == null) return null;
    return _weightInDisplayUnit(weight) * reps;
  }

  double _weightInDisplayUnit(Weight weight) {
    final unit = exercise.weightUnit;
    return unit == WeightUnit.kilograms ? weight.kilograms : weight.pounds;
  }

  String _formatWeight(double value) =>
      '${_formatAmount(value)}${exercise.weightUnit.label}';

  String _formatAmount(double value) {
    final rounded = value.roundToDouble();
    return (value - rounded).abs() < 0.05
        ? rounded.round().toString()
        : value.toStringAsFixed(1);
  }

  String _formatSeconds(double value) {
    final totalSeconds = value.round();
    if (totalSeconds < 60) return '${totalSeconds}s';
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    if (seconds == 0) return '${minutes}m';
    return '${minutes}m ${seconds}s';
  }
}
