import 'package:ethan_ui/ethan_ui.dart';
import 'package:material_ui/material_ui.dart';

/// The line joining one set's status icon to the next one's, beside whatever
/// happened between them. Takes no height of its own without a [child].
class const SetRail({
  /// How much of the line is filled, from the earlier set down.
  final double fractionFilled = 1,
  final Widget? child,
}) extends StatelessWidget {
  /// Where text starts beside the line, for content that lines up with it.
  static const contentIndent = 28.0;

  /// Reaches into the rows above and below, stopping just short of their icons.
  static const _reach = 4.0;
  static const _width = 4.0;

  /// Centers the line under the rows' 16-wide icons.
  static const _left = 6.0;

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      Positioned(
        left: _left,
        top: -_reach,
        bottom: -_reach,
        width: _width,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            color: EColors.surfaceRaised,
            borderRadius: ELayout.borderRadiusPill,
          ),
          child: AnimatedFractionallySizedBox(
            // One clock tick, so the line moves steadily between ticks.
            duration: const Duration(seconds: 1),
            alignment: Alignment.topCenter,
            heightFactor: fractionFilled,
            child: const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [EColors.success, EColors.pending],
                ),
                borderRadius: ELayout.borderRadiusPill,
              ),
            ),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(left: contentIndent),
        child: child ?? const SizedBox(width: double.infinity),
      ),
    ],
  );
}
