import 'package:material_ui/material_ui.dart';
import 'package:ethan_ui/ethan_ui.dart';

class const GoalsArchivedToggleRow({
  required final int count,
  required final bool isExpanded,
  required final VoidCallback onArchivedSectionToggled,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onArchivedSectionToggled,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: ELayout.spaceXs),
        child: Row(
          children: [
            Icon(
              isExpanded ? Icons.expand_more : Icons.chevron_right,
              size: 12,
              color: EColors.textMuted,
            ),
            ELayout.hSpace.sm,
            Text(
              isExpanded ? 'Hide Archived' : 'Show Archived ($count)',
              style: EText.caption.copyWith(color: EColors.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}

class const GoalsQuickAddRow({required final VoidCallback onAddGoal})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const SizedBox(height: 32),
        FilledButton(
          onPressed: onAddGoal,
          child: const Text(
            'Add Your First Goal',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}
