import 'package:collection/collection.dart';
import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/balance/comfort_answer.dart';
import 'package:workouts/balance/training_history.dart';
import 'package:workouts/features/progress/evidence/evidence_screen.dart';
import 'package:workouts/features/progress/evidence/evidence_section.dart';

/// Burden from the Health log by week with the training of the same weeks
/// beside it, and each ankle spot on its own.
class const ComfortEvidenceScreen() extends StatelessWidget {
  static const _chartHeight = 130.0;

  static const _worstSeverity = 10.0;

  /// Tall enough to see that a week without symptoms has notes.
  static const _nothingBotheredMark = 0.06;

  /// The same as the comfort trend on the answer card.
  static const _burdenColor = EColors.accentGlow;
  static const _sessionColor = EColors.pending;
  static const _cardioColor = EColors.textMuted;

  @override
  Widget build(BuildContext context) {
    return EvidenceScreen<ComfortAnswer>(
      answerOf: (history) => history.comfort,
      evidenceOf: (history, comfort) => [
        // Always first, so the first answer stays in view while the charts
        // appear below it.
        if (comfort.weeks.isNotEmpty) ...[
          _burdenByWeek(comfort.weeks),
          _trainingByWeek(history, comfort.weeks),
          _ankleSpots(comfort.ankleSpots),
        ],
      ],
    );
  }

  String _weekLabel(DateTime weekStart) =>
      '${weekStart.month}/${weekStart.day}';

  Widget _burdenByWeek(List<ComfortWeek> weeks) {
    final unasked = weeks.where((week) => week.meanBurden == null).toList();
    final peak = weeks.map((week) => week.meanBurden).nonNulls.maxOrNull ?? 0;
    final bad = _worstSeverity;
    return EvidenceSection(
      title: 'Bothering you, by week',
      explanation:
          'From your Health notes. A day adds up its scores out of 10; '
          'a bar is the week\'s average day.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: _chartHeight,
            child: EBarGroupChart<DateTime>(
              valueScale: peak > bad
                  ? EChartValueScale.nice(peak)
                  : EChartValueScale.fixed(
                      min: 0,
                      max: bad,
                      ticks: const [0, 1, 2, 3],
                    ),
              groups: [
                for (final week in weeks)
                  EBarGroup(
                    label: _weekLabel(week.weekStart),
                    bars: [
                      EBar([
                        EBarSegment(
                          id: week.weekStart,
                          value: switch (week.meanBurden) {
                            null => 0,
                            0 => _nothingBotheredMark,
                            final burden => burden,
                          },
                          color: _burdenColor,
                        ),
                      ]),
                    ],
                  ),
              ],
            ),
          ),
          if (weeks.any((week) => week.meanBurden == 0))
            _chartNote('A flat mark: notes, and nothing bothering you.'),
          if (unasked.isNotEmpty)
            _chartNote(
              'No Health notes, so no mark: week of '
              '${unasked.map((week) => _weekLabel(week.weekStart)).join(', ')}.',
            ),
        ],
      ),
    );
  }

  Widget _chartNote(String note) =>
      Text(note, style: EText.caption.copyWith(color: EColors.textMuted));

  Widget _trainingByWeek(TrainingHistory history, List<ComfortWeek> weeks) {
    int inWeek(Iterable<DateTime> moments, DateTime weekStart) => moments
        .where((moment) => TrainingHistory.weekStartOf(moment) == weekStart)
        .length;
    final groups = [
      for (final week in weeks)
        EBarGroup(
          label: _weekLabel(week.weekStart),
          bars: [
            EBar([
              EBarSegment(
                id: 'sessions ${week.weekStart}',
                value: inWeek(
                  history.pastSessions.map((session) => session.startedAt),
                  week.weekStart,
                ).toDouble(),
                color: _sessionColor,
              ),
              EBarSegment(
                id: 'cardio ${week.weekStart}',
                value: inWeek(
                  history.cardioWorkouts.map((workout) => workout.startedAt),
                  week.weekStart,
                ).toDouble(),
                color: _cardioColor,
              ),
            ]),
          ],
        ),
    ];
    return EvidenceSection(
      title: 'Training, same weeks',
      explanation:
          'Here to look at side by side. It does not show that one caused '
          'the other.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: _chartHeight,
            child: EBarGroupChart<String>(
              valueScale: EChartValueScale.nice(
                groups.map((group) => group.bars.single.total).max,
              ),
              groups: groups,
            ),
          ),
          EChartLegend(
            entries: [
              _legendEntry('Sessions', _sessionColor),
              _legendEntry('Cardio workouts', _cardioColor),
            ],
          ),
        ],
      ),
    );
  }

  EChartLegendEntry _legendEntry(String label, Color color) =>
      EChartLegendEntry(
        swatch: Container(width: 10, height: 10, color: color),
        label: label,
      );

  Widget _ankleSpots(List<AnkleSpot> spots) {
    return EvidenceSection(
      title: 'Ankle spots',
      explanation: 'Times noted in Health at each spot.',
      child: spots.isEmpty
          ? Text(
              'Nothing noted at an ankle in the last 8 weeks.',
              style: EText.body.small,
            )
          : ELabelValueTable(
              rows: [
                _spotRow(
                  spot: const SizedBox.shrink(),
                  before: _columnHeader('4 wk before'),
                  lately: _columnHeader('Last 4 wk'),
                ),
                for (final spot in spots)
                  _spotRow(
                    spot: _spotName(spot),
                    before: _count(spot.countInFourWeeksBefore),
                    lately: _count(spot.countInLastFourWeeks),
                  ),
              ],
            ),
    );
  }

  Widget _spotRow({
    required Widget spot,
    required Widget before,
    required Widget lately,
  }) {
    final columnWidth = ELayout.typeSize(96);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: ELayout.spaceXs),
      child: Row(
        children: [
          Expanded(child: spot),
          SizedBox(width: columnWidth, child: before),
          SizedBox(width: columnWidth, child: lately),
        ],
      ),
    );
  }

  Widget _columnHeader(String header) => Text(
    header,
    textAlign: TextAlign.end,
    style: EText.label.small.copyWith(color: EColors.textMuted),
  );

  Widget _count(int count) =>
      Text('$count', textAlign: TextAlign.end, style: EText.label.large);

  Widget _spotName(AnkleSpot spot) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(spot.label, style: EText.body.small),
      Text(
        'Last ${spot.lastReportedAt.monthDayCaption}, '
        '${spot.latestSeverity}/10',
        style: EText.caption.copyWith(color: EColors.textMuted),
      ),
    ],
  );
}
