import 'package:ethan_ui/ethan_ui.dart';
import 'package:material_ui/material_ui.dart';

class const BlockNavigationBar({
  required final int blockNumber,
  required final int totalBlocks,
  required final VoidCallback? onPrevious,
  required final VoidCallback? onNext,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: ELayout.spaceLg),
    child: Row(
      children: [
        Expanded(
          child: Text(
            'Block $blockNumber of $totalBlocks',
            style: EText.caption.copyWith(color: EColors.textSecondary),
          ),
        ),
        navigationButton(
          icon: Icons.chevron_left,
          tooltip: 'Previous block',
          onPressed: onPrevious,
        ),
        navigationButton(
          icon: Icons.chevron_right,
          tooltip: 'Next block',
          onPressed: onNext,
        ),
      ],
    ),
  );

  Widget navigationButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback? onPressed,
  }) => IconButton(
    visualDensity: VisualDensity.compact,
    tooltip: tooltip,
    onPressed: onPressed,
    icon: Icon(
      icon,
      color: onPressed == null ? EColors.textMuted : EColors.textSecondary,
      size: 20,
    ),
  );
}
