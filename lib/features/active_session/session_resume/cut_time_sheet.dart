import 'package:clock/clock.dart';
import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/features/active_session/session_resume/cut_time_timeline.dart';
import 'package:workouts/models/heart_rate_sample.dart';
import 'package:workouts/models/session.dart';

/// Picks the instant to cut the session clock back to, as minutes back or as a
/// time of day; both read the same choice. Pops it, or null when dismissed.
class const CutTimeSheet._({
  required final Session session,
  required final List<HeartRateSample> heartRateSamples,
  required final DateTime openedAt,
}) extends StatefulWidget {
  static Future<DateTime?> show(
    BuildContext context, {
    required Session session,
    required List<HeartRateSample> heartRateSamples,
  }) => showModalBottomSheet<DateTime>(
    context: context,
    backgroundColor: EColors.backgroundLift,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => CutTimeSheet._(
      session: session,
      heartRateSamples: heartRateSamples,
      openedAt: clock.now(),
    ),
  );

  @override
  State<CutTimeSheet> createState() => _CutTimeSheetState();
}

class _CutTimeSheetState() extends State<CutTimeSheet> {
  static const _presetMinutes = [5, 10, 15, 30];
  static const _initialMinutes = 15;

  late DateTime _since = _instantMinutesBack(_initialMinutes);

  /// A picked time of day the session never saw.
  TimeOfDay? _rejectedTime;

  Duration get _cut =>
      widget.session.countedSince(_since, now: widget.openedAt);

  int get _minutes => (_cut.inSeconds / Duration.secondsPerMinute).round();

  int get _longestMinutes =>
      (widget.session.elapsedAt(widget.openedAt).inSeconds /
              Duration.secondsPerMinute)
          .ceil();

  DateTime _instantMinutesBack(int minutes) => widget.session
      .instantCountingBack(Duration(minutes: minutes), now: widget.openedAt);

  void _select(DateTime since) => setState(() {
    _since = since;
    _rejectedTime = null;
  });

  void _selectMinutes(int minutes) =>
      _select(_instantMinutesBack(minutes.clamp(1, _longestMinutes)));

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(
        ELayout.spaceLg,
        0,
        ELayout.spaceLg,
        ELayout.spaceLg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Cut time', style: EText.sectionTitle),
          ELayout.vSpace.md,
          _readouts(),
          ELayout.vSpace.sm,
          _presets(),
          ELayout.vSpace.md,
          CutTimeTimeline(
            session: widget.session,
            heartRateSamples: widget.heartRateSamples,
            now: widget.openedAt,
            since: _since,
            onInstantScrubbed: (instant) => _selectMinutes(
              (widget.session
                          .countedSince(instant, now: widget.openedAt)
                          .inSeconds /
                      Duration.secondsPerMinute)
                  .round(),
            ),
          ),
          ELayout.vSpace.md,
          _consequence(),
          ELayout.vSpace.md,
          FilledButton.icon(
            onPressed: _cut > Duration.zero
                ? () => Navigator.of(context).pop(_since)
                : null,
            icon: const Icon(Icons.content_cut, size: 16),
            label: Text('Cut $_minutes min'),
          ),
        ],
      ),
    ),
  );

  Widget _readouts() => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: _readout('Minutes back', _minutesStepper())),
        ELayout.hSpace.md,
        Expanded(child: _readout('Since', _sinceTime())),
      ],
    ),
  );

  Widget _readout(String caption, Widget value) => DecoratedBox(
    decoration: BoxDecoration(
      color: EColors.surface,
      borderRadius: BorderRadius.circular(ELayout.radiusMd),
      border: Border.all(color: EColors.border),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: ELayout.spaceSm),
      child: Column(
        children: [
          Text(
            caption,
            style: EText.caption.copyWith(color: EColors.textTertiary),
          ),
          Expanded(child: Center(child: value)),
        ],
      ),
    ),
  );

  Widget _minutesStepper() => Row(
    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
    children: [
      IconButton(
        tooltip: 'One minute less',
        onPressed: _minutes > 1 ? () => _selectMinutes(_minutes - 1) : null,
        icon: const Icon(Icons.remove),
      ),
      Text('$_minutes', style: EText.sectionTitle),
      IconButton(
        tooltip: 'One minute more',
        onPressed: _minutes < _longestMinutes
            ? () => _selectMinutes(_minutes + 1)
            : null,
        icon: const Icon(Icons.add),
      ),
    ],
  );

  Widget _sinceTime() => TextButton.icon(
    onPressed: _pickSinceTime,
    icon: const Icon(Icons.schedule, size: 16),
    label: Text(_since.clockTime(), style: EText.sectionTitle),
  );

  Widget _presets() => Wrap(
    alignment: WrapAlignment.spaceBetween,
    children: [
      for (final minutes in _presetMinutes)
        ChoiceChip(
          label: Text('$minutes min'),
          selected: _minutes == minutes,
          showCheckmark: false,
          onSelected: minutes <= _longestMinutes
              ? (_) => _selectMinutes(minutes)
              : null,
        ),
    ],
  );

  Widget _consequence() {
    if (_rejectedTime case final TimeOfDay rejected) {
      return Text(
        '${rejected.format(context)} is outside this session.',
        style: EText.caption.copyWith(color: EColors.warning),
      );
    }
    final Duration left = widget.session.elapsedAt(widget.openedAt) - _cut;
    return Text(
      'The clock goes back to ${left.formattedClock}. Heart rate since '
      '${_since.clockTime()} is deleted. Logged sets stay.',
      style: EText.caption.copyWith(color: EColors.textTertiary),
    );
  }

  Future<void> _pickSinceTime() async {
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      helpText: 'Cut since',
      initialTime: TimeOfDay.fromDateTime(_since.toLocal()),
    );
    if (picked == null || !mounted) return;
    final DateTime? since = widget.session.instantAtClockTime(
      picked.hour,
      picked.minute,
      now: widget.openedAt,
    );
    if (since == null) {
      setState(() => _rejectedTime = picked);
      return;
    }
    _select(since);
  }
}
