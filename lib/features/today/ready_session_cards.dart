import 'package:ethan_ui/ethan_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/features/today/today_state.dart';

/// Name, length, and how the plan fits what was asked.
class const ReadySessionSummary(
  final TodayReady today, {
  required final bool showsReason,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Expanded(child: Text(today.template.name, style: EText.title)),
            ELayout.hSpace.md,
            Text('${today.template.minutes} min', style: EText.label.medium),
          ],
        ),
        if (showsReason && today.reason.isNotEmpty) ...[
          ELayout.vSpace.xs,
          Text(today.reason, style: EText.body.small.secondary),
        ],
      ],
    );
  }
}
