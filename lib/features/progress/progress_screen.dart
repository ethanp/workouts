import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/balance/progress_answer.dart';
import 'package:workouts/balance/return_after_gap.dart';
import 'package:workouts/balance/training_history.dart';
import 'package:workouts/features/history/activity_provider.dart';
import 'package:workouts/features/history/apple_health_import_status.dart';
import 'package:workouts/features/history/apple_health_sync_button.dart';
import 'package:workouts/features/history/charts/history_chart_carousel.dart';
import 'package:workouts/features/history/training_record.dart';
import 'package:workouts/features/library/locations_provider.dart';
import 'package:workouts/features/progress/answer_card.dart';
import 'package:workouts/features/progress/answer_trends.dart';
import 'package:workouts/features/progress/evidence/comfort_evidence_screen.dart';
import 'package:workouts/features/progress/physical_freedom_screen.dart';
import 'package:workouts/features/progress/evidence/strength_evidence_screen.dart';
import 'package:workouts/features/progress/next_time_label.dart';
import 'package:workouts/features/settings/settings_gear.dart';
import 'package:workouts/models/training_location.dart';
import 'package:workouts/providers/training_history_provider.dart';

/// Is it working? The charts, led by cardio points, then the three answers and
/// everything that was done.
class const ProgressScreen() extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool nothingRecorded =
        ref.watch(activityListProvider).value?.isEmpty ?? false;
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: EAppHeader(
        title: 'Progress',
        automaticallyImplyLeading: false,
        actions: [
          if (defaultTargetPlatform == TargetPlatform.iOS)
            const AppleHealthSyncButton(),
          const SettingsGear(),
        ],
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            const AppleHealthImportStatus(),
            Expanded(
              child: EPageList(
                children: [
                  if (!nothingRecorded) ...[
                    const HistoryChartCarousel(),
                    ELayout.vSpace.xl,
                  ],
                  _answers(ref),
                  ELayout.vSpace.xl,
                  TrainingRecord(nothingRecorded: nothingRecorded),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _answers(WidgetRef ref) {
    return ref
        .watch(trainingHistoryProvider)
        .when(
          skipLoadingOnReload: true,
          data: (history) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (history.returnAfterGap case final gap?)
                _lastSessionNote(history, gap),
              _answerGrid(history, ref.watch(locationsProvider).value ?? []),
            ],
          ),
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) =>
              Text('Unable to read your progress: $error', style: EText.error),
        );
  }

  /// Said once here, so cards short of recent records do not read as a new
  /// person's.
  Widget _lastSessionNote(TrainingHistory history, ReturnAfterGap gap) {
    final lastSession = history.now.shiftedByDays(-gap.daysAway);
    return Padding(
      padding: const EdgeInsets.only(bottom: ELayout.spaceMd),
      child: Text(
        'Last session ${lastSession.monthDayCaption}, '
        '${gap.weeksAway} weeks ago.',
        style: EText.body.small,
      ),
    );
  }

  Widget _answerGrid(
    TrainingHistory history,
    List<TrainingLocation> locations,
  ) {
    final trends = AnswerTrends(history);
    return EBalancedRowsTileGrid(
      minTileWidth: 260,
      gutter: ELayout.spaceMd,
      tiles: [
        AnswerCard(
          answer: history.strength,
          trend: trends.strength(),
          nextStep: history.strength.verdict == AnswerVerdict.steady
              ? history.strength.mainMove?.nextTimeLabel(history, locations)
              : null,
          evidence: const StrengthEvidenceScreen(),
        ),
        FreedomCard(history.freedom),
        AnswerCard(
          answer: history.comfort,
          trend: trends.comfort(),
          evidence: const ComfortEvidenceScreen(),
        ),
      ],
    );
  }
}
