import 'package:ethan_ui/ethan_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';
import 'package:workouts/models/body_check_in.dart';
import 'package:workouts/providers/current_time_provider.dart';
import 'package:workouts/services/repositories/body_check_ins_repository.dart';

const _uuid = Uuid();

/// "Anything bothering you?" on its own, away from a session's ending.
class const BodyCheckInSheet._() {
  /// Returns once the sheet closes. "All good" closes it; after a complaint it
  /// stays, saying what changes, until dismissed. [sessionId] is the session the answer follows.
  static Future<void> show(BuildContext context, {String? sessionId}) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        backgroundColor: EColors.backgroundLift,
        builder: (sheetContext) => SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              ELayout.spaceLg,
              0,
              ELayout.spaceLg,
              ELayout.spaceLg,
            ),
            child: BodyCheckInQuestion(
              sessionId: sessionId,
              onSaved: (checkIn) {
                if (!checkIn.isAllGood) return;
                // A sheet dismissed during the save must not pop the screen
                // underneath it.
                if (ModalRoute.of(sheetContext)?.isCurrent ?? false) {
                  Navigator.of(sheetContext).pop();
                }
              },
            ),
          ),
        ),
      );
}

/// The question with its answers. "All good" saves in one tap; picking a spot
/// asks how bad (and for an ankle, which part) before it can be saved. Saving
/// again after "Change" replaces the same check-in. Never answering writes
/// nothing.
class const BodyCheckInQuestion({
  final String? sessionId,
  final ValueChanged<BodyCheckIn>? onSaved,
  super.key,
}) extends ConsumerStatefulWidget {
  @override
  ConsumerState<BodyCheckInQuestion> createState() =>
      _BodyCheckInQuestionState();
}

class _BodyCheckInQuestionState() extends ConsumerState<BodyCheckInQuestion> {
  final _checkInId = _uuid.v4();
  final Map<_BotheringSpot, _SpotAnswer> _picked = {};
  BodyCheckIn? _savedCheckIn;
  bool _isSaving = false;

  /// Null while a picked spot still lacks an answer.
  List<BodyComplaint>? get _complaints {
    final complaints = [
      for (final spot in _BotheringSpot.values)
        if (_picked[spot] case final answer?) spot.complaint(answer),
    ];
    if (complaints.contains(null)) return null;
    return complaints.nonNulls.toList();
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Anything bothering you?', style: EText.sectionTitle),
      ELayout.vSpace.md,
      if (_savedCheckIn case final savedCheckIn?)
        _savedAnswer(savedCheckIn)
      else ...[
        _spotChoices(),
        for (final spot in _BotheringSpot.values)
          if (_picked[spot] case final answer?) _spotDetail(spot, answer),
        ELayout.vSpace.md,
        _saveButton(),
      ],
    ],
  );

  Widget _spotChoices() => Wrap(
    spacing: ELayout.spaceSm,
    runSpacing: ELayout.spaceSm,
    children: [
      for (final spot in _BotheringSpot.values)
        _choice(
          spot.label,
          selected: _picked.containsKey(spot),
          onActivated: () => setState(() {
            if (_picked.remove(spot) == null) _picked[spot] = _SpotAnswer();
          }),
        ),
    ],
  );

  Widget _spotDetail(_BotheringSpot spot, _SpotAnswer answer) => Padding(
    key: ValueKey('complaint ${spot.label}'),
    padding: const EdgeInsets.only(top: ELayout.spaceLg),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(spot.label, style: EText.label.medium),
        ELayout.vSpace.sm,
        _severityChoices(answer),
        if (spot.ankleSide != null) ...[
          ELayout.vSpace.sm,
          _anklePartChoices(answer),
        ],
      ],
    ),
  );

  Widget _severityChoices(_SpotAnswer answer) => Wrap(
    spacing: ELayout.spaceSm,
    runSpacing: ELayout.spaceSm,
    children: [
      for (final severity in ComplaintSeverity.values)
        _choice(
          severity.label,
          selected: answer.severity == severity,
          onActivated: () => setState(() => answer.severity = severity),
        ),
    ],
  );

  Widget _anklePartChoices(_SpotAnswer answer) => Wrap(
    spacing: ELayout.spaceSm,
    runSpacing: ELayout.spaceSm,
    children: [
      for (final part in AnklePart.values)
        _choice(
          part.label,
          selected: answer.anklePart == part,
          onActivated: () => setState(() => answer.anklePart = part),
        ),
    ],
  );

  Widget _choice(
    String label, {
    required bool selected,
    required VoidCallback onActivated,
  }) => Semantics(
    button: true,
    selected: selected,
    child: EFilterChip(
      label: label,
      color: selected ? EColors.accentGlow : EColors.textMuted,
      selected: selected,
      onActivated: onActivated,
    ),
  );

  Widget _saveButton() {
    final List<BodyComplaint>? complaints = _complaints;
    return FilledButton(
      onPressed: complaints == null || _isSaving
          ? null
          : () => _save(complaints),
      child: Text(_picked.isEmpty ? 'All good' : 'Save'),
    );
  }

  Widget _savedAnswer(BodyCheckIn savedCheckIn) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          if (savedCheckIn.isAllGood) ...[
            const Icon(Icons.check, size: 18, color: EColors.success),
            ELayout.hSpace.sm,
          ],
          Expanded(
            child: Text(
              savedCheckIn.isAllGood
                  ? 'All good.'
                  : savedCheckIn.complaints
                        .map(
                          (complaint) =>
                              '${complaint.label}: ${complaint.severity.name}',
                        )
                        .join('\n'),
              style: EText.body.small,
            ),
          ),
          TextButton(
            onPressed: () => setState(() => _savedCheckIn = null),
            child: const Text('Change'),
          ),
        ],
      ),
      if (!savedCheckIn.isAllGood) ...[
        ELayout.vSpace.sm,
        Text(_whatChanges(savedCheckIn), style: EText.body.small),
      ],
    ],
  );

  /// What `WorkoutContext` does with the latest check-in: a sore ankle rules
  /// exercises out, and every complaint is sent with the request.
  String _whatChanges(BodyCheckIn checkIn) {
    final ankles = checkIn.complaints.whereType<AnkleComplaint>().length;
    if (ankles == 0) {
      return 'Noted. The next session you build will take it into account.';
    }
    final others = ankles < checkIn.complaints.length
        ? ' They take the rest into account too.'
        : '';
    return 'Noted. Sessions you build will leave out jumping, running and hard '
        'balance work until a check-in without '
        '${ankles == 1 ? 'the ankle' : 'the ankles'}.$others';
  }

  Future<void> _save(List<BodyComplaint> complaints) async {
    final checkIn = BodyCheckIn(
      id: _checkInId,
      recordedAt: ref.read(currentTimeProvider)(),
      sessionId: widget.sessionId,
      complaints: complaints,
    );
    setState(() => _isSaving = true);
    try {
      await ref.read(bodyCheckInsRepositoryProvider).save(checkIn);
    } catch (error, stackTrace) {
      errorBus.add(AppError('Save check-in', error, stackTrace));
      if (mounted) setState(() => _isSaving = false);
      return;
    }
    if (!mounted) return;
    setState(() {
      _isSaving = false;
      _savedCheckIn = checkIn;
    });
    widget.onSaved?.call(checkIn);
  }
}

/// One of the chips. Each ankle is its own spot, so both can be bothering at
/// once, each with its own severity and part.
enum _BotheringSpot({required final String label, final AnkleSide? ankleSide}) {
  back(label: 'Back'),
  neck(label: 'Neck'),
  leftAnkle(label: 'Left ankle', ankleSide: AnkleSide.left),
  rightAnkle(label: 'Right ankle', ankleSide: AnkleSide.right);

  /// Null until [answer] says enough about this spot.
  BodyComplaint? complaint(_SpotAnswer answer) {
    final severity = answer.severity;
    if (severity == null) return null;
    switch (this) {
      case back:
        return BackComplaint(severity: severity);
      case neck:
        return NeckComplaint(severity: severity);
      case leftAnkle:
      case rightAnkle:
        final part = answer.anklePart;
        if (part == null) return null;
        return AnkleComplaint(severity: severity, side: ankleSide!, part: part);
    }
  }
}

class _SpotAnswer() {
  ComplaintSeverity? severity;
  AnklePart? anklePart;
}
