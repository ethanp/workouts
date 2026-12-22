import 'package:ethan_ui/ethan_ui.dart';
import 'package:ethan_utils/ethan_utils.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:workouts/providers/current_time_provider.dart';
import 'package:uuid/uuid.dart';
import 'package:workouts/models/movement_self_check.dart';
import 'package:workouts/services/repositories/movement_self_checks_repository.dart';

const _log = ELogger('MovementSelfCheckSheet');

/// The movement self-check. Nothing is filled in ahead, and it can be saved
/// only once every item is answered.
class const MovementSelfCheckSheet() extends ConsumerStatefulWidget {
  static Future<void> show(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: ELayout.feedContentMaxWidth),
    builder: (_) => const MovementSelfCheckSheet(),
  );

  @override
  ConsumerState<MovementSelfCheckSheet> createState() =>
      _MovementSelfCheckSheetState();
}

class _MovementSelfCheckSheetState()
    extends ConsumerState<MovementSelfCheckSheet> {
  final _leftLegSeconds = TextEditingController();
  final _rightLegSeconds = TextEditingController();
  MovementQuality? _deepSquat;
  MovementQuality? _leftShoulder;
  MovementQuality? _rightShoulder;
  bool _saving = false;
  String? _saveFailure;

  @override
  void dispose() {
    _leftLegSeconds.dispose();
    _rightLegSeconds.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      decoration: const BoxDecoration(
        color: EColors.backgroundLift,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(ELayout.radiusXl),
        ),
      ),
      child: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: ELayout.pagePadding.plusBottomInset(context),
        child: _form(),
      ),
    );
  }

  Widget _form() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Movement check',
          textAlign: TextAlign.center,
          style: EText.sectionTitle,
        ),
        ELayout.vSpace.md,
        ..._balance(),
        ELayout.vSpace.lg,
        ..._deepSquatItem(),
        ELayout.vSpace.lg,
        ..._shoulderRotation(),
        if (_saveFailure != null) ...[
          ELayout.vSpace.md,
          Text(_saveFailure!, style: EText.error),
        ],
        ELayout.vSpace.lg,
        _actions(),
      ],
    );
  }

  List<Widget> _instructions(String title, String how) => [
    Text(title, style: EText.label.large),
    Text(how, style: EText.caption.copyWith(color: EColors.textMuted)),
    ELayout.vSpace.sm,
  ];

  List<Widget> _balance() => [
    ..._instructions(
      'Balance on one leg',
      'Barefoot, hands on hips. Count until the other foot touches down.',
    ),
    Row(
      children: [
        Expanded(child: _secondsField('Left leg', _leftLegSeconds)),
        ELayout.hSpace.md,
        Expanded(child: _secondsField('Right leg', _rightLegSeconds)),
      ],
    ),
  ];

  Widget _secondsField(String label, TextEditingController seconds) {
    return TextField(
      controller: seconds,
      keyboardType: TextInputType.number,
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(3),
      ],
      decoration: InputDecoration(labelText: label, suffixText: 's'),
      onChanged: (_) => setState(() {}),
    );
  }

  List<Widget> _deepSquatItem() => [
    ..._instructions(
      'Deep squat',
      'Feet shoulder width, heels down, sit as low as you can.',
    ),
    _qualityChoice(_deepSquat, (quality) => _deepSquat = quality),
  ];

  List<Widget> _shoulderRotation() => [
    ..._instructions(
      'Shoulder rotation',
      'Reach one hand down your back from above and the other up from below. '
          'The side on top is the one you are rating.',
    ),
    Text('Left', style: EText.label.small),
    _qualityChoice(_leftShoulder, (quality) => _leftShoulder = quality),
    ELayout.vSpace.sm,
    Text('Right', style: EText.label.small),
    _qualityChoice(_rightShoulder, (quality) => _rightShoulder = quality),
  ];

  Widget _qualityChoice(
    MovementQuality? chosen,
    void Function(MovementQuality quality) choose,
  ) {
    return SegmentedButton<MovementQuality>(
      emptySelectionAllowed: true,
      showSelectedIcon: false,
      segments: [
        for (final quality in MovementQuality.values)
          ButtonSegment(
            value: quality,
            label: Text(quality.label, textAlign: TextAlign.center),
          ),
      ],
      selected: {?chosen},
      onSelectionChanged: (selection) {
        // Tapping the chosen segment again would clear it; keep the answer.
        if (selection.isEmpty) return;
        setState(() => choose(selection.single));
      },
    );
  }

  Widget _actions() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ELayout.hSpace.sm,
        FilledButton(
          onPressed: _answered == null || _saving ? null : _save,
          child: const Text('Save'),
        ),
      ],
    );
  }

  /// Null until every item is answered.
  MovementSelfCheck? get _answered {
    final left = int.tryParse(_leftLegSeconds.text);
    final right = int.tryParse(_rightLegSeconds.text);
    final squat = _deepSquat;
    final leftShoulder = _leftShoulder;
    final rightShoulder = _rightShoulder;
    if (left == null || right == null || squat == null) return null;
    if (leftShoulder == null || rightShoulder == null) return null;
    return MovementSelfCheck(
      id: const Uuid().v4(),
      recordedAt: ref.read(currentTimeProvider)(),
      leftLegBalanceSeconds: left,
      rightLegBalanceSeconds: right,
      deepSquat: squat,
      leftShoulderRotation: leftShoulder,
      rightShoulderRotation: rightShoulder,
    );
  }

  Future<void> _save() async {
    final repository = ref.read(movementSelfChecksRepositoryProvider);
    setState(() {
      _saving = true;
      _saveFailure = null;
    });
    try {
      await repository.save(_answered!);
    } catch (error, stackTrace) {
      _log.error('Saving the movement check failed', error, stackTrace);
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveFailure = 'Not saved: $error';
      });
      return;
    }
    if (mounted) Navigator.of(context).pop();
  }
}
