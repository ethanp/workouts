import 'package:material_ui/material_ui.dart';
import 'package:ethan_ui/ethan_ui.dart';
import 'package:workouts/features/active_session/session_resume/block_navigation_hint_row.dart';
import 'package:workouts/features/active_session/session_resume/session_resume_action_row.dart';
import 'package:workouts/models/heart_rate_sample.dart';
import 'package:workouts/models/session.dart';
import 'package:workouts/widgets/cardio_metrics_card.dart';

class const SessionResumeMetricsPanel({
  required final Session session,
  required final List<HeartRateSample> heartRateSamples,
  required final bool? watchConnected,
  required final VoidCallback? onPreviousBlock,
  required final VoidCallback? onNextBlock,
  required final VoidCallback onTogglePause,
  required final VoidCallback onAddNote,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: ELayout.spaceLg,
      vertical: ELayout.spaceSm,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        BlockNavigationHintRow(
          onPrevious: onPreviousBlock,
          onNext: onNextBlock,
        ),
        if (watchConnected == true || heartRateSamples.isNotEmpty) ...[
          ELayout.vSpace.sm,
          CardioMetricsCard(samples: heartRateSamples, showLatest: true),
        ] else if (watchConnected == null) ...[
          ELayout.vSpace.sm,
          Text(
            'For Apple Watch heart rate, open this workout in History → List on your iPhone.',
            style: EText.caption.copyWith(color: EColors.textTertiary),
          ),
        ],
        ELayout.vSpace.sm,
        SessionResumeActionRow(
          isPaused: session.isPaused,
          watchConnected: watchConnected,
          onTogglePause: onTogglePause,
          onAddNote: onAddNote,
        ),
      ],
    ),
  );
}
