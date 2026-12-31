import 'dart:async';

import 'package:clock/clock.dart';
import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/features/today/draft_update.dart';

/// What was asked, how far the coach is with it, and a way out.
class const DraftUpdateProgress({
  required final DraftUpdate update,
  required final VoidCallback onCancelled,
}) extends StatefulWidget {
  @override
  State<DraftUpdateProgress> createState() => _DraftUpdateProgressState();
}

class _DraftUpdateProgressState() extends State<DraftUpdateProgress> {
  late final Timer _everySecond;

  @override
  void initState() {
    super.initState();
    _everySecond = Timer.periodic(
      const Duration(seconds: 1),
      (_) => setState(() {}),
    );
  }

  @override
  void dispose() {
    _everySecond.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        '“${widget.update.words}”',
        style: EText.body.small,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      ELayout.vSpace.sm,
      _stepBars(),
      Row(
        children: [
          Expanded(
            child: Semantics(
              liveRegion: true,
              child: Text(widget.update.caption, style: EText.label.medium),
            ),
          ),
          Text(
            clock.now().difference(widget.update.startedAt).formattedSeconds,
            style: EText.body.small.muted,
          ),
          ELayout.hSpace.sm,
          TextButton(
            onPressed: widget.onCancelled,
            child: const Text('Cancel'),
          ),
        ],
      ),
    ],
  );

  /// One bar per step: full once done, moving while under way.
  Widget _stepBars() => Row(
    spacing: ELayout.spaceSm,
    children: [
      for (final step in DraftUpdateStep.values)
        Expanded(
          child: LinearProgressIndicator(
            value: switch (step.index - widget.update.step.index) {
              < 0 => 1,
              0 => null,
              _ => 0,
            },
            minHeight: 4,
            borderRadius: BorderRadius.circular(2),
            backgroundColor: EColors.surfaceRaised,
          ),
        ),
    ],
  );
}
