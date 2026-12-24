import 'package:ethan_ui/ethan_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Adds or removes a warmup set. A null callback hides that side.
class const WarmupSetStepper({
  required final VoidCallback? onAdded,
  required final VoidCallback? onRemoved,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final hasMinus = onRemoved != null;
    final hasPlus = onAdded != null;
    return Container(
      height: 32,
      decoration: BoxDecoration(
        color: EColors.surface,
        borderRadius: BorderRadius.circular(ELayout.radiusSm),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hasMinus)
            _stepButton(
              icon: Icons.remove_circle_outline,
              onPressed: onRemoved!,
            ),
          Padding(
            // When an icon button is adjacent, its own internal padding
            // already separates it from the label so xs is enough; when
            // there's no icon on a given side, fall back to md so the label
            // doesn't kiss the pill edge.
            padding: EdgeInsets.only(
              left: hasMinus ? ELayout.spaceXs : ELayout.spaceMd,
              right: hasPlus ? ELayout.spaceXs : ELayout.spaceMd,
            ),
            child: Text(
              'Warmup',
              style: EText.caption.copyWith(
                color: EColors.textSecondary,
                fontWeight: EText.emphasisWeight,
              ),
            ),
          ),
          if (hasPlus)
            _stepButton(icon: Icons.add_circle_outline, onPressed: onAdded!),
        ],
      ),
    );
  }

  Widget _stepButton({
    required IconData icon,
    required VoidCallback onPressed,
  }) => IconButton(
    visualDensity: VisualDensity.compact,
    style: IconButton.styleFrom(
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      minimumSize: const Size(32, 32),
      padding: const EdgeInsets.symmetric(horizontal: ELayout.spaceSm),
    ),
    onPressed: onPressed,
    icon: Icon(icon, size: 18, color: EColors.textSecondary),
  );
}
