import 'package:ethan_ui/ethan_ui.dart';
import 'package:material_ui/material_ui.dart';

/// The flat card of Progress and its evidence screens, matching the history
/// charts below them.
class const ProgressPanel({
  required final Widget child,
  final VoidCallback? onActivated,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(ELayout.radiusMd);
    return Material(
      color: EColors.backgroundLift,
      shape: RoundedRectangleBorder(
        borderRadius: borderRadius,
        side: const BorderSide(color: EColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onActivated,
        child: Padding(
          padding: const EdgeInsets.all(ELayout.spaceMd),
          child: child,
        ),
      ),
    );
  }
}
