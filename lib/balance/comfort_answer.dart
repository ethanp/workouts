import 'package:collection/collection.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:workouts/balance/progress_answer.dart';
import 'package:workouts/balance/training_history.dart';
import 'package:workouts/models/body_check_in.dart';

extension SeverityBurden on ComplaintSeverity {
  /// Mild 1, moderate 2, bad 3.
  int get burden => index + 1;
}

extension ComplaintBurden on BodyCheckIn {
  /// The burdens of its complaints, added up.
  int get burden =>
      complaints.map((complaint) => complaint.severity.burden).sum;
}

/// One week of check-ins, for charting.
class const ComfortWeek({
  required final DateTime weekStart,
  required final int checkInCount,
  required final int complaintCount,

  /// Mean burden per check-in; null in a week without one.
  final double? meanBurden,
});

/// Ankle complaints at one spot over the last 8 weeks.
class const AnkleSpot({
  required final AnkleSide side,
  required final AnklePart part,
  required final int countInLastFourWeeks,
  required final int countInFourWeeksBefore,
  required final DateTime lastReportedAt,
  required final ComplaintSeverity latestSeverity,
}) {
  /// "Left ankle, outer".
  String get label =>
      AnkleComplaint(severity: latestSeverity, side: side, part: part).label;
}

/// Is less bothering the person? Compares the burden of an average check-in,
/// so logging more often does not read as hurting more.
class const ComfortAnswer({
  required super.verdict,
  required super.sentence,
  required final List<ComfortWeek> weeks,
  required final List<AnkleSpot> ankleSpots,
  final double? meanBurdenInLastFourWeeks,
  final double? meanBurdenInFourWeeksBefore,
}) extends ProgressAnswer {
  /// A change must be at least this much burden per check-in, and a quarter.
  static const _smallestBurdenChange = 0.25;

  factory fromHistory(TrainingHistory history) {
    final recent = history.checkIns
        .where((checkIn) => history.isInLastFourWeeks(checkIn.recordedAt))
        .toList();
    final earlier = history.checkIns
        .where((checkIn) => history.isInFourWeeksBefore(checkIn.recordedAt))
        .toList();
    final eightWeeks = [...earlier, ...recent];
    final recentMean = _meanBurden(recent);
    final earlierMean = _meanBurden(earlier);
    final verdict = _verdict(recent, earlier);
    return ComfortAnswer(
      verdict: verdict,
      sentence: switch (verdict) {
        AnswerVerdict.notEnoughYet => switch (eightWeeks.length) {
          0 => 'Say if anything is bothering you to start tracking this.',
          1 =>
            '1 check-in so far. Comparing takes a few in each of two months.',
          final count =>
            '$count check-ins so far. Comparing takes a few in each of two '
                'months.',
        },
        AnswerVerdict.better =>
          'Less has been bothering you than the month before.',
        AnswerVerdict.worse =>
          'More has been bothering you than the month before.',
        AnswerVerdict.steady =>
          recentMean == 0 && earlierMean == 0
              ? 'Nothing has been bothering you.'
              : 'About as much has been bothering you as the month before.',
      },
      weeks: _weeks(history, eightWeeks),
      ankleSpots: _ankleSpots(history, eightWeeks),
      meanBurdenInLastFourWeeks: recentMean,
      meanBurdenInFourWeeksBefore: earlierMean,
    );
  }

  @override
  String get title => 'Comfort';

  static double? _meanBurden(List<BodyCheckIn> checkIns) {
    if (checkIns.isEmpty) return null;
    return checkIns.map((checkIn) => checkIn.burden).sum / checkIns.length;
  }

  static AnswerVerdict _verdict(
    List<BodyCheckIn> recent,
    List<BodyCheckIn> earlier,
  ) {
    if (recent.length < ProgressAnswer.fewestPointsPerWindow ||
        earlier.length < ProgressAnswer.fewestPointsPerWindow) {
      return AnswerVerdict.notEnoughYet;
    }
    final before = _meanBurden(earlier)!;
    final change = _meanBurden(recent)! - before;
    if (change.abs() < _smallestBurdenChange || change.abs() < before / 4) {
      return AnswerVerdict.steady;
    }
    return change < 0 ? AnswerVerdict.better : AnswerVerdict.worse;
  }

  static List<ComfortWeek> _weeks(
    TrainingHistory history,
    List<BodyCheckIn> eightWeeks,
  ) {
    if (eightWeeks.isEmpty) return const [];
    final byWeek = groupBy(
      eightWeeks,
      (checkIn) => TrainingHistory.weekStartOf(checkIn.recordedAt),
    );
    final currentWeek = TrainingHistory.weekStartOf(history.now);
    return [
      for (
        var weekStart = byWeek.keys.first;
        !weekStart.isAfter(currentWeek);
        weekStart = weekStart.shiftedByDays(7)
      )
        ComfortWeek(
          weekStart: weekStart,
          checkInCount: byWeek[weekStart]?.length ?? 0,
          complaintCount:
              byWeek[weekStart]
                  ?.map((checkIn) => checkIn.complaints.length)
                  .sum ??
              0,
          meanBurden: _meanBurden(byWeek[weekStart] ?? const []),
        ),
    ];
  }

  static List<AnkleSpot> _ankleSpots(
    TrainingHistory history,
    List<BodyCheckIn> eightWeeks,
  ) {
    final reportsBySpot = <String, List<BodyCheckIn>>{};
    final latestBySpot = <String, AnkleComplaint>{};
    for (final checkIn in eightWeeks) {
      for (final complaint in checkIn.complaints.whereType<AnkleComplaint>()) {
        final spot = '${complaint.side.name} ${complaint.part.name}';
        reportsBySpot.putIfAbsent(spot, () => []).add(checkIn);
        latestBySpot[spot] = complaint;
      }
    }
    return [
      for (final MapEntry(key: spot, value: reports) in reportsBySpot.entries)
        AnkleSpot(
          side: latestBySpot[spot]!.side,
          part: latestBySpot[spot]!.part,
          countInLastFourWeeks: reports
              .where((checkIn) => history.isInLastFourWeeks(checkIn.recordedAt))
              .length,
          countInFourWeeksBefore: reports
              .where(
                (checkIn) => history.isInFourWeeksBefore(checkIn.recordedAt),
              )
              .length,
          lastReportedAt: reports.last.recordedAt,
          latestSeverity: latestBySpot[spot]!.severity,
        ),
    ].sortedBy<num>((spot) => -spot.lastReportedAt.millisecondsSinceEpoch);
  }
}
