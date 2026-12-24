import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/balance/physical_freedom.dart';
import 'package:workouts/features/progress/ankle_question.dart';
import 'package:workouts/features/progress/evidence/evidence_section.dart';
import 'package:workouts/features/progress/progress_panel.dart';
import 'package:workouts/models/distance_bucket.dart';
import 'package:workouts/models/freedom_observation.dart';
import 'package:workouts/providers/training_history_provider.dart';

class const FreedomCard(final PhysicalFreedom freedom) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => ProgressPanel(
    onActivated: () => Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const PhysicalFreedomScreen()),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text('Physical freedom', style: EText.sectionTitle),
            ),
            const Icon(Icons.chevron_right, size: 18, color: EColors.textMuted),
          ],
        ),
        ELayout.vSpace.xs,
        Text(freedom.summary, style: EText.body.small),
        ELayout.vSpace.sm,
        Text(
          freedom.ask
              ? 'How are your ankles today?'
              : 'Running · Walking · Posture & mobility',
          style: EText.caption,
        ),
      ],
    ),
  );
}

class const PhysicalFreedomScreen() extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    backgroundColor: Colors.transparent,
    appBar: const EAppHeader(title: 'Physical freedom'),
    body: SafeArea(
      bottom: false,
      child: ref
          .watch(trainingHistoryProvider)
          .when(
            skipLoadingOnReload: true,
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, _) =>
                Text('Could not load checks: $error', style: EText.error),
            data: (history) => EPageScrollView(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: ELayout.contentMaxWidth,
                  ),
                  child: _evidence(history.freedom),
                ),
              ),
            ),
          ),
    ),
  );

  Widget _evidence(PhysicalFreedom freedom) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: ELayout.spaceMd,
    children: [
      if (!freedom.hidden(FreedomMeasure.ankles) && freedom.yesterday != null)
        AnkleQuestion(freedom.yesterday!),
      if (freedom.days.isNotEmpty)
        EBalancedRowsTileGrid(
          minTileWidth: 320,
          gutter: ELayout.spaceMd,
          tiles: [
            for (final activity in [freedom.runs, freedom.walks])
              if (activity.workouts.isNotEmpty)
                _DistanceHistory(activity, freedom),
          ],
        ),
      if ((!freedom.hidden(FreedomMeasure.ankles) &&
              freedom.yesterday == null) ||
          freedom.nextDayComfort != null ||
          freedom.days.any((day) => day.response != null))
        _Recovery(freedom),
      _Mobility(freedom),
      if (freedom.history.selfChecks.isNotEmpty)
        ProgressPanel(
          child: ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text('Earlier movement checks', style: EText.cardTitle),
            children: [
              for (final check in freedom.history.selfChecks.reversed)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(check.recordedAt.toLocal().relativeDayOrDate),
                  subtitle: Text(
                    'Balance L/R ${check.leftLegBalanceSeconds}/${check.rightLegBalanceSeconds} s · Squat ${check.deepSquat.label}\nShoulders L/R ${check.leftShoulderRotation.label} / ${check.rightShoulderRotation.label}',
                  ),
                ),
            ],
          ),
        ),
    ],
  );
}

class const _DistanceHistory(
  final OutingHistory activity,
  final PhysicalFreedom freedom,
) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final recent = activity.days.where(
      (day) => freedom.history.isInLastFourWeeks(day.date),
    );
    final earlier = activity.days.where(
      (day) => freedom.history.isInFourWeeksBefore(day.date),
    );
    final priorQuiet = activity.longest(earlier, unnoticed: true);
    final quiet = activity.longest(recent, unnoticed: true);
    return EvidenceSection(
      title: activity.kind.label,
      explanation: 'Longest outing · pace per mile',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: ELayout.spaceSm,
        children: [
          for (final entry in {
            'Last 4 weeks': recent,
            '4 weeks before': earlier,
          }.entries)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(entry.key, style: EText.caption),
                Text(switch (activity.longest(entry.value)) {
                  final workout? => activity.describe(workout),
                  null => 'No distance recorded',
                }, style: EText.body.small),
              ],
            ),
          if (quiet != null || priorQuiet != null)
            Text(
              'Ankles unnoticed next day · longest\n${priorQuiet?.displayDistanceMeters.milesCaption ?? '—'} → ${quiet?.displayDistanceMeters.milesCaption ?? '—'}',
              style: EText.body.small,
            ),
          if (activity.kind == Outing.run &&
              !freedom.hidden(FreedomMeasure.ankles))
            Text(
              quiet != null && quiet.displayDistanceMeters >= metersPerMile
                  ? 'Mile recorded with ankles unnoticed next day'
                  : 'Milestone · a mile with ankles unnoticed next day',
              style: EText.caption,
            ),
        ],
      ),
    );
  }
}

class const _Recovery(final PhysicalFreedom freedom) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final answered = freedom.days.where((day) => day.response != null);
    final groups = <String, Iterable<ActiveDay>>{
      'Running': answered.where((day) => day.kind == Outing.run),
      'Walking · up to 45 min': answered.where(
        (day) => day.kind == Outing.walk && day.seconds <= 2700,
      ),
      'Walking · over 45 min': answered.where(
        (day) => day.kind == Outing.walk && day.seconds > 2700,
      ),
      'Run and walk': answered.where((day) => day.kind == Outing.mixed),
    };
    return EvidenceSection(
      title: 'Next-day resilience',
      explanation: 'Last 8 weeks · days with an answer',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: ELayout.spaceSm,
        children: [
          if (freedom.nextDayComfort case final summary?)
            Text(summary, style: EText.body.small),
          if (answered.isEmpty &&
              !freedom.hidden(FreedomMeasure.ankles) &&
              freedom.yesterday == null)
            Text(
              'After a recorded walk or run, Today offers one optional ankle question.',
              style: EText.body.small,
            ),
          for (final group in groups.entries)
            if (group.value.isNotEmpty)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(group.key, style: EText.label.medium),
                  Text(
                    '${group.value.length} ${group.value.length == 1 ? 'day' : 'days'} · ${_counts(group.value)}',
                    style: EText.body.small,
                  ),
                ],
              ),
          if (answered.isNotEmpty)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text('Daily answers', style: EText.label.medium),
              children: [
                for (final day in answered.toList().reversed)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      '${day.date.monthDayCaption} · ${day.activity}',
                    ),
                    subtitle: Text(day.response!.label),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  String _counts(Iterable<ActiveDay> days) => [
    for (final response in AnkleResponse.values)
      if (days.any((day) => day.response == response))
        '${days.where((day) => day.response == response).length} ${response.label.toLowerCase()}',
  ].join(' · ');
}

class const _Mobility(final PhysicalFreedom freedom) extends StatefulWidget {
  @override
  State<_Mobility> createState() => _MobilityState();
}

class _MobilityState() extends State<_Mobility> {
  FreedomPhase _phase = FreedomPhase.before;
  bool _manage = false;
  @override
  Widget build(BuildContext context) => EvidenceSection(
    title: 'Posture & mobility',
    trailing: TextButton(
      onPressed: () => setState(() => _manage = !_manage),
      child: Text(_manage ? 'Done' : 'Manage'),
    ),
    explanation: _manage
        ? 'Hiding a check keeps its history.'
        : 'Tap any answer to save it for today. Tap another to correct it.',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: ELayout.spaceSm,
      children: [
        if (!_manage) ...[
          SegmentedButton<FreedomPhase>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: FreedomPhase.before,
                label: Text('Before stretching'),
              ),
              ButtonSegment(
                value: FreedomPhase.after,
                label: Text('After stretching'),
              ),
            ],
            selected: {_phase},
            onSelectionChanged: (selection) =>
                setState(() => _phase = selection.single),
          ),
        ],
        for (final measure in FreedomMeasure.values)
          if (_manage ||
              measure != FreedomMeasure.ankles &&
                  !widget.freedom.hidden(measure))
            _check(measure),
      ],
    ),
  );

  Widget _check(FreedomMeasure measure) {
    final phase = _manage ? FreedomPhase.visibility : _phase;
    final day = _manage ? 'all' : widget.freedom.history.now.dayKey;
    final choices = FreedomChoices(
      measure: measure,
      day: day,
      phase: phase,
      selected: widget.freedom.reading(measure, phase, day)?.reading,
    );
    final title = Text(
      measure == FreedomMeasure.ankles
          ? 'Next-day ankle question'
          : measure.label,
      style: EText.label.medium,
    );
    if (_manage) {
      return Row(
        children: [
          Expanded(child: title),
          choices,
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(),
        if (measure.distance)
          Row(
            children: [
              Expanded(child: title),
              choices,
            ],
          )
        else ...[
          title,
          choices,
        ],
        if (widget.freedom.trend(measure, phase) case final trend?)
          Text(trend, style: EText.caption),
        if (phase == FreedomPhase.before)
          if (widget.freedom.overnight(measure) case final retention?)
            Text(retention, style: EText.caption),
      ],
    );
  }
}
