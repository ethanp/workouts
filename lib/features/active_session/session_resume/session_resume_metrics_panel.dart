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
  required final VoidCallback onClockCutRequested,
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
        if (watchConnected != null || heartRateSamples.isNotEmpty) ...[
          MinimizableHeartRateCard(
            session: session,
            samples: heartRateSamples,
            watchConnected: watchConnected,
          ),
          ELayout.vSpace.sm,
        ] else ...[
          Text(
            'For Apple Watch heart rate, open this workout in History → List on your iPhone.',
            style: EText.caption.copyWith(color: EColors.textTertiary),
          ),
          ELayout.vSpace.sm,
        ],
        SessionResumeActionRow(
          isPaused: session.isPaused,
          onTogglePause: onTogglePause,
          onClockCutRequested: onClockCutRequested,
          onAddNote: onAddNote,
        ),
      ],
    ),
  );
}
