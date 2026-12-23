import 'package:material_ui/material_ui.dart';
import 'package:ethan_ui/ethan_ui.dart';
import 'package:workouts/features/active_session/session_resume/minimizable_heart_rate_card.dart';
import 'package:workouts/features/active_session/session_resume/session_resume_action_row.dart';
import 'package:workouts/models/heart_rate_sample.dart';
import 'package:workouts/models/session.dart';

class const SessionResumeMetricsPanel({
  required final Session session,
  required final List<HeartRateSample> heartRateSamples,
  required final bool? watchConnected,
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
        if (watchConnected == true || heartRateSamples.isNotEmpty) ...[
          MinimizableHeartRateCard(samples: heartRateSamples),
          ELayout.vSpace.sm,
        ] else if (watchConnected == null) ...[
          Text(
            'For Apple Watch heart rate, open this workout in History → List on your iPhone.',
            style: EText.caption.copyWith(color: EColors.textTertiary),
          ),
          ELayout.vSpace.sm,
        ],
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
