import 'dart:async';

import 'package:clock/clock.dart';
import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/features/today/today_state.dart';
import 'package:workouts/models/session.dart';

/// The running or paused session with its clock, and the way back into it.
/// Opening a paused session leaves it paused.
class const SessionInProgressCard({
  required final TodayInProgress today,
  required final VoidCallback onOpened,
}) extends StatefulWidget {
  @override
  State<SessionInProgressCard> createState() => _SessionInProgressCardState();
}

class _SessionInProgressCardState() extends State<SessionInProgressCard> {
  late final Timer _everySecond;

  @override
  void initState() {
    super.initState();
    _everySecond = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!widget.today.session.isPaused) setState(() {});
    });
  }

  @override
  void dispose() {
    _everySecond.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Session session = widget.today.session;
    final int loggedSets = session.blocks.fold(
      0,
      (count, block) => count + block.logs.length,
    );
    return ECard(
      onActivated: widget.onOpened,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _runningOrPaused(session),
          ELayout.vSpace.sm,
          Text(widget.today.name ?? 'Session', style: EText.title),
          ELayout.vSpace.xs,
          Text(
            '${session.elapsedAt(clock.now()).formattedClock} elapsed · '
            '$loggedSets ${loggedSets == 1 ? 'set' : 'sets'} logged',
            style: EText.body.small,
          ),
          ELayout.vSpace.lg,
          FilledButton.icon(
            onPressed: widget.onOpened,
            icon: const Icon(Icons.arrow_forward),
            label: const Text('Back to session'),
          ),
        ],
      ),
    );
  }

  Widget _runningOrPaused(Session session) {
    final Color color = session.isPaused ? EColors.warning : EColors.success;
    return Row(
      children: [
        Icon(
          session.isPaused ? Icons.pause_circle : Icons.play_circle,
          color: color,
          size: 20,
        ),
        ELayout.hSpace.sm,
        Text(
          session.isPaused ? 'Session paused' : 'Session in progress',
          style: EText.label.medium.copyWith(color: color),
        ),
      ],
    );
  }
}
