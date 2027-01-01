import 'package:collection/collection.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:workouts/balance/progress_answer.dart';
import 'package:workouts/balance/training_history.dart';
import 'package:workouts/features/workout_generation/symptom_log.dart';

/// One week of the Health log, for charting.
class const ComfortWeek({
  required final DateTime weekStart,
  required final int noteCount,
  required final int symptomCount,

  /// Mean burden per day; null in a week without a Health note.
  final double? meanBurden,
});

/// Ankle symptoms at one spot over the last 8 weeks.
class const AnkleSpot({
  /// "Left outer ankle".
  required final String label,
  required final int countInLastFourWeeks,
  required final int countInFourWeeksBefore,
  required final DateTime lastReportedAt,
  required final int latestSeverity,
});

/// Is less bothering the person? A day's burden adds up the worst score of
/// each symptom noted that day, so noting one thing often does not read as
/// hurting more. Health records what hurts, so a day without a symptom counts
/// as nothing, from the first note on.
class const ComfortAnswer({
  required super.verdict,
  required super.sentence,
  required final List<ComfortWeek> weeks,
  required final List<AnkleSpot> ankleSpots,
  final double? meanBurdenInLastFourWeeks,
  final double? meanBurdenInFourWeeksBefore,
}) extends ProgressAnswer {
  /// A change must be at least this much burden per day, and a quarter.
  static const _smallestBurdenChange = 0.75;

  factory fromHistory(TrainingHistory history) {
    bool isInEightWeeks(DateTime moment) =>
        history.isInLastFourWeeks(moment) ||
        history.isInFourWeeksBefore(moment);
    final List<DateTime> noteDays = history.healthLog.noteTimes
        .where(isInEightWeeks)
        .map((moment) => moment.startOfDay)
        .sortedBy((day) => day);
    final List<NotedSymptom> symptoms = history.healthLog.symptoms
        .where((symptom) => isInEightWeeks(symptom.notedAt))
        .sortedBy((symptom) => symptom.notedAt);
    final burdens = _burdenByDay(history, noteDays, symptoms);
    final recentMean = _meanBurden(burdens, history.isInLastFourWeeks);
    final earlierMean = _meanBurden(burdens, history.isInFourWeeksBefore);
    final verdict =
        _loggedDays(noteDays, history.isInLastFourWeeks) <
                ProgressAnswer.fewestPointsPerWindow ||
            _loggedDays(noteDays, history.isInFourWeeksBefore) <
                ProgressAnswer.fewestPointsPerWindow
        ? AnswerVerdict.notEnoughYet
        : _verdict(recentMean!, earlierMean!);
    return ComfortAnswer(
      verdict: verdict,
      sentence: switch (verdict) {
        AnswerVerdict.notEnoughYet =>
          noteDays.isEmpty
              ? 'Note what bothers you in Health to start tracking this.'
              : 'Comparing takes a few days of Health notes in each of two '
                    'months.',
        AnswerVerdict.better =>
          'Less has been bothering you than the month before.',
        AnswerVerdict.worse =>
          'More has been bothering you than the month before.',
        AnswerVerdict.steady =>
          recentMean == 0 && earlierMean == 0
              ? 'Nothing has been bothering you.'
              : 'About as much has been bothering you as the month before.',
      },
      weeks: _weeks(history, burdens, noteDays, symptoms),
      ankleSpots: _ankleSpots(history, symptoms),
      meanBurdenInLastFourWeeks: recentMean,
      meanBurdenInFourWeeksBefore: earlierMean,
    );
  }

  @override
  String get title => 'Comfort';

  /// Every day from the first note through today.
  static Map<DateTime, int> _burdenByDay(
    TrainingHistory history,
    List<DateTime> noteDays,
    List<NotedSymptom> symptoms,
  ) {
    if (noteDays.isEmpty) return const {};
    final byDay = groupBy(symptoms, (symptom) => symptom.notedAt.startOfDay);
    return {
      for (
        var day = noteDays.first;
        history.daysAgo(day) >= 0;
        day = day.shiftedByDays(1)
      )
        day: groupBy(byDay[day] ?? const <NotedSymptom>[], (noted) => noted.key)
            .values
            .map(
              (sameSymptom) => sameSymptom.map((noted) => noted.severity).max,
            )
            .sum,
    };
  }

  static double? _meanBurden(
    Map<DateTime, int> burdens,
    bool Function(DateTime day) isCounted,
  ) {
    final counted = [
      for (final MapEntry(key: day, value: burden) in burdens.entries)
        if (isCounted(day)) burden,
    ];
    return counted.isEmpty ? null : counted.sum / counted.length;
  }

  static int _loggedDays(
    List<DateTime> noteDays,
    bool Function(DateTime day) isCounted,
  ) => noteDays.toSet().where(isCounted).length;

  static AnswerVerdict _verdict(double recentMean, double earlierMean) {
    final change = recentMean - earlierMean;
    if (change.abs() < _smallestBurdenChange ||
        change.abs() < earlierMean / 4) {
      return AnswerVerdict.steady;
    }
    return change < 0 ? AnswerVerdict.better : AnswerVerdict.worse;
  }

  static List<ComfortWeek> _weeks(
    TrainingHistory history,
    Map<DateTime, int> burdens,
    List<DateTime> noteDays,
    List<NotedSymptom> symptoms,
  ) {
    if (noteDays.isEmpty) return const [];
    final notesByWeek = groupBy(noteDays, TrainingHistory.weekStartOf);
    final symptomsByWeek = groupBy(
      symptoms,
      (symptom) => TrainingHistory.weekStartOf(symptom.notedAt),
    );
    final currentWeek = TrainingHistory.weekStartOf(history.now);
    return [
      for (
        var weekStart = TrainingHistory.weekStartOf(noteDays.first);
        !weekStart.isAfter(currentWeek);
        weekStart = weekStart.shiftedByDays(7)
      )
        ComfortWeek(
          weekStart: weekStart,
          noteCount: notesByWeek[weekStart]?.length ?? 0,
          symptomCount: symptomsByWeek[weekStart]?.length ?? 0,
          meanBurden: notesByWeek.containsKey(weekStart)
              ? _meanBurden(
                  burdens,
                  (day) => TrainingHistory.weekStartOf(day) == weekStart,
                )
              : null,
        ),
    ];
  }

  static List<AnkleSpot> _ankleSpots(
    TrainingHistory history,
    List<NotedSymptom> symptoms,
  ) {
    final reportsBySpot = groupBy(
      symptoms.where((symptom) => symptom.isAnkle),
      (symptom) => symptom.key,
    );
    return [
      for (final reports in reportsBySpot.values)
        AnkleSpot(
          label: reports.last.label,
          countInLastFourWeeks: reports
              .where((noted) => history.isInLastFourWeeks(noted.notedAt))
              .length,
          countInFourWeeksBefore: reports
              .where((noted) => history.isInFourWeeksBefore(noted.notedAt))
              .length,
          lastReportedAt: reports.last.notedAt,
          latestSeverity: reports.last.severity,
        ),
    ].sortedBy<num>((spot) => -spot.lastReportedAt.millisecondsSinceEpoch);
  }
}
