import 'package:ethan_ui/ethan_ui.dart';
import 'package:material_ui/material_ui.dart';

/// A small pill that selects one scope of a view (an activity type, a chart).
/// The selected pill is filled with [color]; the others sit on the surface.
class const ScopeChip({
  required final String label,
  required final bool isSelected,
  required final VoidCallback onActivated,
  final Color color = EColors.accent,
  super.key,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final Color background = isSelected ? color : EColors.surface;
    return Padding(
      padding: const EdgeInsets.only(right: ELayout.spaceSm),
      child: InkWell(
        onTap: onActivated,
        borderRadius: BorderRadius.circular(ELayout.radiusMd),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: ELayout.spaceMd,
            vertical: ELayout.spaceXs,
          ),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(ELayout.radiusMd),
          ),
          child: Text(
            label,
            style: EText.caption.copyWith(
              color: _labelColor(background),
              fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
            ),
          ),
        ),
      ),
    );
  }

  Color _labelColor(Color background) {
    if (!isSelected) return EColors.textPrimary;
    if (background.computeLuminance() > 0.55) return const Color(0xFF1C1C1E);
    return Colors.white;
  }
}
