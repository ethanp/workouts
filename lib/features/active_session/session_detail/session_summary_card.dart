import 'package:material_ui/material_ui.dart';
import 'package:ethan_ui/ethan_ui.dart';
import 'package:workouts/models/session.dart';
import 'package:ethan_utils/ethan_utils.dart';

class const SessionSummaryCard({
  required final Session session,
  final VoidCallback? onEditDuration,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final finishedAt = session.completedAt ?? session.startedAt;
    return Container(
      padding: const EdgeInsets.all(ELayout.spaceLg),
      decoration: BoxDecoration(
        color: EColors.backgroundLift,
        borderRadius: BorderRadius.circular(ELayout.radiusXl),
        border: Border.all(color: EColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Summary', style: EText.sectionTitle),
              _statusBadge(),
            ],
          ),
          ELayout.vSpace.md,
          _durationRow(),
          ELayout.vSpace.sm,
          _summaryRow(
            icon: Icons.calendar_today,
            label: 'Completed',
            value:
                '${finishedAt.relativeDayOrDate} at '
                '${finishedAt.clockTime()}',
          ),
          if (session.feeling?.isNotEmpty ?? false) ...[
            ELayout.vSpace.sm,
            _summaryRow(
              icon: Icons.favorite,
              label: 'Feeling',
              value: session.feeling!,
            ),
          ],
          if (session.notes?.isNotEmpty ?? false) ...[
            ELayout.vSpace.md,
            Text('Notes', style: EText.cardTitle),
            ELayout.vSpace.xs,
            Text(
              session.notes!,
              style: EText.body.medium.copyWith(color: EColors.textTertiary),
            ),
          ],
        ],
      ),
    );
  }

  Widget _durationRow() {
    return Row(
      children: [
        Icon(Icons.access_time, size: 20, color: EColors.textTertiary),
        ELayout.hSpace.sm,
        Text(
          'Duration: ',
          style: EText.body.medium.copyWith(color: EColors.textTertiary),
        ),
        Flexible(
          child: Text(
            _durationText(session.duration),
            style: EText.body.medium,
          ),
        ),
        if (onEditDuration != null) ...[
          ELayout.hSpace.md,
          TextButton.icon(
            style: TextButton.styleFrom(
              foregroundColor: EColors.accent,
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(
                horizontal: ELayout.spaceSm,
                vertical: ELayout.spaceXs,
              ),
            ),
            onPressed: onEditDuration,
            icon: const Icon(Icons.edit, size: 14),
            label: Text(
              'Edit',
              style: EText.body.small.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ],
    );
  }

  Widget _summaryRow({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // One text line tall, so the icon centers on the first line when the
        // value wraps.
        SizedBox(
          height: EText.body.medium.fontSize! * EText.body.medium.height!,
          child: Icon(icon, size: 20, color: EColors.textTertiary),
        ),
        ELayout.hSpace.sm,
        Text(
          '$label: ',
          style: EText.body.medium.copyWith(color: EColors.textTertiary),
        ),
        Expanded(child: Text(value, style: EText.body.medium)),
      ],
    );
  }

  Widget _statusBadge() {
    final isComplete = session.isComplete;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: ELayout.spaceSm,
        vertical: ELayout.spaceXs,
      ),
      decoration: BoxDecoration(
        color: isComplete ? EColors.success : EColors.accent,
        borderRadius: BorderRadius.circular(ELayout.radiusSm),
      ),
      child: Text(
        isComplete ? 'Completed' : 'In Progress',
        style: EText.label.small.copyWith(
          color: Colors.white,

          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  String _durationText(Duration? duration) {
    if (duration == null) return 'N/A';
    final minutes = duration.inMinutes;
    final seconds = duration.inSeconds % 60;
    return '${minutes}m ${seconds}s';
  }
}
