import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:material_ui/material_ui.dart';

/// A time large enough to read at arm's length, with a quiet word beside it.
class const TimerReading({
  required final Duration time,
  required final String caption,

  /// Whether the time is a plan rather than a running clock.
  final bool isWaiting = false,
}) extends StatelessWidget {
  static TextStyle get timeStyle => EText.headline.large.copyWith(
    fontSize: ELayout.typeSize(34),
    fontWeight: FontWeight.w600,
    height: 1.1,
    fontFeatures: const [FontFeature.tabularFigures()],
  );

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.baseline,
    textBaseline: TextBaseline.alphabetic,
    children: [
      Text(
        time.formattedMinutesSeconds,
        style: isWaiting ? timeStyle.muted : timeStyle,
      ),
      ELayout.hSpace.sm,
      Text(
        caption,
        style: EText.caption.muted.copyWith(
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    ],
  );
}

/// A small secondary control beside a [TimerReading].
class const TimerButton({
  required final String label,
  required final VoidCallback onPressed,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => OutlinedButton(
    style: OutlinedButton.styleFrom(
      minimumSize: const Size(0, 34),
      padding: const EdgeInsets.symmetric(horizontal: ELayout.spaceMd),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      textStyle: EText.label.medium,
    ),
    onPressed: onPressed,
    child: Text(label),
  );
}
