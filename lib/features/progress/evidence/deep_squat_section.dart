import 'dart:async';

import 'package:clock/clock.dart';
import 'package:ethan_ui/ethan_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/features/progress/evidence/evidence_section.dart';
import 'package:workouts/models/deep_squat_path.dart';
import 'package:workouts/services/repositories/deep_squat_repository.dart';

/// The steps toward an effortless deep squat, and a timer for a hold at the
/// step being worked on. Tapping a step marks it easy, or takes the mark back.
class const DeepSquatSection() extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pathAsync = ref.watch(deepSquatPathProvider);
    final DeepSquatPath? path = pathAsync.value;
    return EvidenceSection(
      title: 'Effortless deep squat',
      explanation: 'Your own path. Mark a step when it feels easy.',
      child: path == null
          ? Text(
              pathAsync.hasError
                  ? 'Unable to read your path: ${pathAsync.error}'
                  : 'Reading your path...',
              style: EText.body.small,
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final step in DeepSquatStep.values) _step(ref, path, step),
                ELayout.vSpace.sm,
                _HoldTimerButton(
                  saveHold: (duration) => ref
                      .read(deepSquatRepositoryProvider)
                      .saveHold(path.currentStep, duration),
                ),
              ],
            ),
    );
  }

  Widget _step(WidgetRef ref, DeepSquatPath path, DeepSquatStep step) {
    final DateTime? easySince = path.easySince[step];
    final bool isCurrent = easySince == null && step == path.currentStep;
    final String caption = easySince != null
        ? 'Easy since ${DateFormat.MMMd().format(easySince)}'
        : isCurrent
        ? _currentCaption(path.longestHoldAt(step))
        : step.hint;
    return InkWell(
      onTap: () {
        final repository = ref.read(deepSquatRepositoryProvider);
        easySince == null
            ? repository.markEasy(step)
            : repository.unmarkEasy(step);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: ELayout.spaceXs),
        child: Row(
          children: [
            Icon(
              easySince != null
                  ? Icons.check_circle
                  : isCurrent
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              size: 20,
              color: easySince != null
                  ? EColors.success
                  : isCurrent
                  ? EColors.accent
                  : EColors.textMuted,
            ),
            ELayout.hSpace.sm,
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    step.title,
                    style: EText.label.large.copyWith(
                      color: easySince != null || isCurrent
                          ? null
                          : EColors.textMuted,
                    ),
                  ),
                  Text(
                    caption,
                    style: EText.caption.copyWith(color: EColors.textMuted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _currentCaption(Duration? longestHold) =>
      longestHold == null ? 'Now' : 'Now · longest ${longestHold.inSeconds} s';
}

/// Times one hold: a tap starts it, a second tap ends and saves it. Leaving the
/// screen drops a running hold.
class const _HoldTimerButton({
  required final Future<void> Function(Duration duration) saveHold,
}) extends StatefulWidget {
  @override
  State<_HoldTimerButton> createState() => _HoldTimerButtonState();
}

class _HoldTimerButtonState() extends State<_HoldTimerButton> {
  /// The wall clock, not a Stopwatch, which stops while the phone sleeps.
  DateTime? _startedAt;
  Timer? _redrawEverySecond;

  @override
  void dispose() {
    _redrawEverySecond?.cancel();
    super.dispose();
  }

  void _startOrEndHold() {
    final DateTime? startedAt = _startedAt;
    if (startedAt != null) {
      _redrawEverySecond?.cancel();
      _startedAt = null;
      final held = clock.now().difference(startedAt);
      // A double tap is not a hold.
      if (held.inSeconds >= 1) widget.saveHold(held);
    } else {
      _startedAt = clock.now();
      _redrawEverySecond = Timer.periodic(
        const Duration(seconds: 1),
        (_) => setState(() {}),
      );
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final DateTime? startedAt = _startedAt;
    return FilledButton.icon(
      onPressed: _startOrEndHold,
      icon: Icon(startedAt == null ? Icons.timer_outlined : Icons.stop),
      label: Text(
        startedAt == null
            ? 'Time a hold now'
            : 'Stop · ${clock.now().difference(startedAt).inSeconds} s',
      ),
    );
  }
}
